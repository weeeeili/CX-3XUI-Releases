#!/bin/bash

red='\033[0;31m'
green='\033[0;32m'
blue='\033[0;34m'
yellow='\033[0;33m'
plain='\033[0m'

# Release source (override with env vars to point at another fork):
#   XUI_REPO_OWNER is the GitHub username/org that owns the fork. The default
#   below is a placeholder — replace it with the real username before
#   publishing, or export XUI_REPO_OWNER=<username> when running the script.
XUI_REPO_OWNER="${XUI_REPO_OWNER:=weeeeili}"
XUI_REPO_NAME="${XUI_REPO_NAME:=CX-3XUI-Releases}"

xui_folder="${XUI_MAIN_FOLDER:=/usr/local/x-ui}"
xui_service="${XUI_SERVICE:=/etc/systemd/system}"

# Don't edit this config
b_source="${BASH_SOURCE[0]}"
while [ -h "$b_source" ]; do
    b_dir="$(cd -P "$(dirname "$b_source")" > /dev/null 2>&1 && pwd || pwd -P)"
    b_source="$(readlink "$b_source")"
    [[ $b_source != /* ]] && b_source="$b_dir/$b_source"
done
cur_dir="$(cd -P "$(dirname "$b_source")" > /dev/null 2>&1 && pwd || pwd -P)"
script_name=$(basename "$0")

# Check command exist function
_command_exists() {
    type "$1" &> /dev/null
}

# Fail, log and exit script function
_fail() {
    local msg=${1}
    echo -e "${red}${msg}${plain}"
    exit 2
}

# Records this run's outcome for the panel's web updater to poll, since it
# launches this script detached and has no other way to learn whether it
# finished. Written to a fixed path outside XUI_MAIN_FOLDER so it survives
# the update regardless of what happens to that folder. The EXIT trap below
# covers every exit path in this file, including the bare `exit 1`/`exit 2`
# calls that don't go through _fail.
xui_update_run_id="${XUI_UPDATE_RUN_ID:-0}"
[[ "${xui_update_run_id}" =~ ^[0-9]+$ ]] || xui_update_run_id="0"
xui_update_status_file="${XUI_UPDATE_STATUS_FILE:-/etc/x-ui/update-status.json}"

_write_update_status() {
    local state="$1"
    local exit_code="$2"
    local status_dir
    status_dir="$(dirname "${xui_update_status_file}")"
    mkdir -p "${status_dir}" > /dev/null 2>&1
    local tmp_file="${xui_update_status_file}.tmp.$$"
    printf '{"runId":"%s","state":"%s","exitCode":%s,"finishedAt":%s}\n' \
        "${xui_update_run_id}" "${state}" "${exit_code}" "$(date +%s)" > "${tmp_file}" 2> /dev/null
    mv -f "${tmp_file}" "${xui_update_status_file}" > /dev/null 2>&1
}

_report_update_exit() {
    local code=$?
    if [[ "${code}" -eq 0 ]]; then
        _write_update_status "success" "0"
    else
        _write_update_status "failed" "${code}"
    fi
}
trap _report_update_exit EXIT
trap 'exit 143' TERM
trap 'exit 130' INT

# check root
[[ $EUID -ne 0 ]] && _fail "FATAL ERROR: Please run this script with root privilege."

if _command_exists curl; then
    curl_bin=$(which curl)
else
    _fail "ERROR: Command 'curl' not found."
fi
# The panel sets XUI_UPDATE_PROXY to its egress bridge's socks5h URL for the GitHub downloads.
# The IP lookups use plain curl so they still report this server's own address.
[[ -n "${XUI_UPDATE_PROXY}" ]] && curl_bin="${curl_bin} --proxy ${XUI_UPDATE_PROXY}"

# Check OS and set release variable
if [[ -f /etc/os-release ]]; then
    source /etc/os-release
    release=$ID
elif [[ -f /usr/lib/os-release ]]; then
    source /usr/lib/os-release
    release=$ID
else
    _fail "Failed to check the system OS, please contact the author!"
fi
echo "The OS release is: $release"

arch() {
    case "$(uname -m)" in
        x86_64 | x64 | amd64) echo 'amd64' ;;
        i*86 | x86) echo '386' ;;
        armv8* | armv8 | arm64 | aarch64) echo 'arm64' ;;
        armv7* | armv7 | arm) echo 'armv7' ;;
        armv6* | armv6) echo 'armv6' ;;
        armv5* | armv5) echo 'armv5' ;;
        s390x) echo 's390x' ;;
        *) echo -e "${red}Unsupported CPU architecture!${plain}" && rm -f "${cur_dir}/${script_name}" > /dev/null 2>&1 && exit 2 ;;
    esac
}

echo "Arch: $(arch)"

gen_random_string() {
    local length="$1"
    openssl rand -base64 $((length * 2)) \
        | tr -dc 'a-zA-Z0-9' \
        | head -c "$length"
}

xui_env_file_path() {
    case "${release}" in
        ubuntu | debian | armbian)
            echo "/etc/default/x-ui"
            ;;
        arch | manjaro | parch | alpine)
            echo "/etc/conf.d/x-ui"
            ;;
        *)
            echo "/etc/sysconfig/x-ui"
            ;;
    esac
}

load_xui_env() {
    local env_file
    env_file="$(xui_env_file_path)"
    if [[ -r "$env_file" ]]; then
        set -a
        # shellcheck disable=SC1090
        source "$env_file"
        set +a
    fi
}

install_base() {
    echo -e "${green}Updating and install dependency packages...${plain}"
    case "${release}" in
        ubuntu | debian | armbian)
            apt-get update > /dev/null 2>&1 && apt-get install -y -q cron curl tar tzdata socat openssl > /dev/null 2>&1
            ;;
        fedora | amzn | virtuozzo | rhel | almalinux | rocky | ol)
            dnf makecache -y > /dev/null 2>&1 && dnf install -y -q cronie curl tar tzdata socat openssl > /dev/null 2>&1
            ;;
        centos)
            if [[ "${VERSION_ID}" =~ ^7 ]]; then
                yum makecache -y > /dev/null 2>&1 && yum install -y -q cronie curl tar tzdata socat openssl > /dev/null 2>&1
            else
                dnf makecache -y > /dev/null 2>&1 && dnf install -y -q cronie curl tar tzdata socat openssl > /dev/null 2>&1
            fi
            ;;
        arch | manjaro | parch)
            pacman -Sy --noconfirm cronie curl tar tzdata socat openssl > /dev/null 2>&1
            ;;
        opensuse-tumbleweed | opensuse-leap)
            zypper refresh > /dev/null 2>&1 && zypper -q install -y cron curl tar timezone socat openssl > /dev/null 2>&1
            ;;
        alpine)
            apk update > /dev/null 2>&1 && apk add dcron curl tar tzdata socat openssl > /dev/null 2>&1
            ;;
        *)
            apt-get update > /dev/null 2>&1 && apt install -y -q cron curl tar tzdata socat openssl > /dev/null 2>&1
            ;;
    esac
}

config_after_update() {
    local panel_needs_restart=0

    echo -e "${yellow}x-ui settings:${plain}"
    if ! ${xui_folder}/x-ui setting -show true; then
        echo -e "${red}Unable to read webBasePath; failed to read panel settings after update.${plain}" >&2
        return 1
    fi
    if ! ${xui_folder}/x-ui migrate; then
        echo -e "${red}Database migration failed after update.${plain}" >&2
        return 1
    fi

    # Properly detect empty cert by checking if cert: line exists and has content after it
    local existing_cert=$(${xui_folder}/x-ui setting -getCert true 2> /dev/null | grep 'cert:' | awk -F': ' '{print $2}' | tr -d '[:space:]')
    local settings existing_webBasePath
    if ! settings=$("${xui_folder}/x-ui" setting -show true) ||
        ! existing_webBasePath=$(printf '%s\n' "$settings" | awk '
            /^get .* failed, error info:/ { failed = 1 }
            /^hasDefaultCredential: (true|false)$/ { credentials++ }
            /^port: [0-9]+$/ { ports++ }
            /^webBasePath:/ { paths++; sub(/^webBasePath: ?/, ""); path = $0 }
            END {
                if (failed || credentials != 1 || ports != 1 || paths != 1 || (path != "" && path !~ /^\//)) exit 1
                print path
            }'); then
        echo -e "${red}Unable to read webBasePath; leaving existing settings unchanged.${plain}" >&2
        return 1
    fi
    existing_webBasePath=${existing_webBasePath#/}
    local existing_port=$(printf '%s\n' "$settings" | awk '/^port: / {print $2}')

    # Get server IP
    local URL_lists=(
        "https://api4.ipify.org"
        "https://ipv4.icanhazip.com"
        "https://v4.api.ipinfo.io/ip"
        "https://ipv4.myexternalip.com/raw"
        "https://4.ident.me"
        "https://check-host.net/ip"
    )
    local server_ip=""
    for ip_address in "${URL_lists[@]}"; do
        local response=$(curl -s -w "\n%{http_code}" --max-time 3 "${ip_address}" 2> /dev/null)
        local http_code=$(echo "$response" | tail -n1)
        local ip_result=$(echo "$response" | head -n-1 | tr -d '[:space:]"')
        if [[ "${http_code}" == "200" && "${ip_result}" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
            server_ip="${ip_result}"
            break
        fi
    done

    # Only used to print the access URL; never prompt, the web updater has no TTY.
    if [[ -z "$server_ip" ]]; then
        server_ip=$(hostname -I 2> /dev/null | awk '{print $1}')
        server_ip="${server_ip:-<server-ip>}"
    fi

    # Only an unset or default root path needs initialization.
    if [[ -z "$existing_webBasePath" ]]; then
        echo -e "${yellow}WebBasePath is missing or set to root. Generating a new one...${plain}"
        local config_webBasePath=$(gen_random_string 18)
        if ! ${xui_folder}/x-ui setting -webBasePath "${config_webBasePath}"; then
            echo -e "${red}Failed to set the new webBasePath.${plain}" >&2
            return 1
        fi
        existing_webBasePath="${config_webBasePath}"
        panel_needs_restart=1
        echo -e "${green}New WebBasePath: ${config_webBasePath}${plain}"
    fi

    # An update only updates the panel: TLS stays exactly as configured. Set it up
    # explicitly from the x-ui menu (SSL Certificate Management).
    local access_scheme="http" access_host="${server_ip}"
    if [[ -n "$existing_cert" ]]; then
        access_scheme="https"
        access_host=$(basename "$(dirname "$existing_cert")")
    fi
    echo ""
    echo -e "${green}═══════════════════════════════════════════${plain}"
    echo -e "${green}     Panel Access Information              ${plain}"
    echo -e "${green}═══════════════════════════════════════════${plain}"
    echo -e "${green}Access URL: ${access_scheme}://${access_host}:${existing_port}/${existing_webBasePath}${plain}"
    echo -e "${green}═══════════════════════════════════════════${plain}"
    if [[ -z "$existing_cert" ]]; then
        echo -e "${yellow}No SSL certificate is configured; the panel is served over HTTP.${plain}"
        echo -e "${yellow}Run 'x-ui' and choose SSL Certificate Management to set one up.${plain}"
    fi

    if [[ "$panel_needs_restart" -eq 1 ]]; then
        echo -e "${yellow}Restarting panel to apply the new web base path...${plain}"
        if ! systemctl restart x-ui 2> /dev/null && ! rc-service x-ui restart 2> /dev/null; then
            echo -e "${red}Failed to restart the panel after setting webBasePath.${plain}" >&2
            return 1
        fi
    fi
    return 0
}

# setup_fail2ban auto-installs and configures fail2ban for the IP Limit feature
# by invoking the freshly downloaded x-ui CLI. IP Limit is load-bearing on
# fail2ban (without it the panel disables the limitIp field and zeroes existing
# limits), so updating an older install should make it work without a manual
# trip through the IP Limit menu. Non-fatal: a fail2ban failure must never abort
# the update. XUI_ENABLE_FAIL2BAN is honored (load_xui_env exports it from the
# persisted env file, so a deliberate opt-out survives updates).
setup_fail2ban() {
    if [[ -n "${XUI_ENABLE_FAIL2BAN+x}" && "${XUI_ENABLE_FAIL2BAN}" != "true" ]]; then
        echo -e "${yellow}XUI_ENABLE_FAIL2BAN=${XUI_ENABLE_FAIL2BAN}, skipping Fail2ban auto-setup.${plain}"
        return 0
    fi

    if [[ ! -x /usr/bin/x-ui ]]; then
        echo -e "${yellow}x-ui CLI not found; skipping Fail2ban auto-setup.${plain}"
        return 0
    fi

    # Scripts older than v3.4.0 have no setup-fail2ban and exit 0 from the
    # usage banner, which would read as success here.
    if ! grep -q '"setup-fail2ban")' /usr/bin/x-ui; then
        echo -e "${yellow}This x-ui.sh predates 'x-ui setup-fail2ban'; skipping Fail2ban auto-setup.${plain}"
        return 0
    fi

    echo -e "${green}Setting up Fail2ban for the IP Limit feature...${plain}"
    if /usr/bin/x-ui setup-fail2ban; then
        echo -e "${green}Fail2ban setup complete.${plain}"
    else
        echo -e "${yellow}Fail2ban setup did not finish; IP Limit stays disabled until you run 'x-ui' and open the IP Limit menu. Continuing.${plain}"
    fi
    return 0
}

# The hardened unit makes /usr, /boot, /efi and /etc read-only. The panel's own
# updater is expected to escape that sandbox by running this script through a
# transient systemd-run unit; when systemd-run is unavailable it starts this
# script as a plain child instead, and that child inherits the sandbox and then
# cannot write anything this update needs. Say so once, up front, instead of
# dying partway through with "Failed to download x-ui".
require_writable_update_paths() {
    local dir probe
    for dir in "${xui_folder%/*}" "/usr/bin"; do
        [[ -n "$dir" && -d "$dir" ]] || continue
        probe="${dir}/.x-ui-write-test.$$"
        # A real write test rather than [[ -w ]]: this runs as root, where a
        # permission bit means little and the test only reflects the file mode
        # and the mount flags, not an immutable attribute or a full filesystem.
        if ! : > "$probe" 2> /dev/null; then
            _fail "ERROR: ${dir} is not writable for this process (read-only mount, attribute or full filesystem). The panel's fallback updater cannot run inside the hardened systemd sandbox; update from the panel UI (which uses systemd-run) or run 'x-ui update' in a shell."
        fi
        rm -f "$probe"
    done
}

# Major version of the local systemd, 0 when it cannot be determined. The
# SystemCallFilter=@system-service group only exists from systemd 239 on (other
# @-named groups exist since 231); on older versions an unknown group is not
# ignored safely, the filter stays in force and leaves a whitelist the panel
# cannot run under.
_xui_systemd_major_version() {
    local version=""
    if command -v systemctl > /dev/null 2>&1; then
        version="$(systemctl --version 2>/dev/null | awk 'NR == 1 {print $2}')"
    fi
    if [[ ! "$version" =~ ^[0-9]+$ ]]; then
        echo 0
        return 0
    fi
    echo "$version"
}

# The shipped units list hardening that older systemd does not know: the
# directive is logged and ignored at load time rather than rejected, so the
# panel still starts, only without that protection. Each entry is the systemd
# release that introduced the directive (systemd.exec(5)); everything else in
# the unit predates the oldest systemd install.sh supports (CentOS 7 has 219).
# SystemCallFilter= is listed because the drop-in only writes it from 239 on.
_xui_warn_unsupported_hardening() {
    local version entry missing=""
    version="$(_xui_systemd_major_version)"
    [[ "$version" -gt 0 ]] || return 0
    for entry in RestrictRealtime:231 ReadWritePaths:231 ProtectKernelTunables:232 \
        ProtectKernelModules:232 RestrictNamespaces:233 LockPersonality:235 \
        SystemCallFilter:239 ProtectHostname:242 RestrictSUIDSGID:242 \
        ProtectKernelLogs:244 ProtectClock:245; do
        if [[ "$version" -lt "${entry##*:}" ]]; then
            missing="${missing:+$missing, }${entry%%:*} (${entry##*:})"
        fi
    done
    [[ -n "$missing" ]] || return 0
    echo -e "${yellow}Note: systemd ${version} ignores part of the hardening in x-ui.service; the panel still starts.${plain}"
    echo "      Not applied, needs a newer systemd: ${missing}."
    if [[ "$version" -lt 231 ]]; then
        echo "      The panel's folders stay writable through ReadWriteDirectories=, the alias this script installs."
    fi
    echo "      The rest of the hardening is in force. Upgrade systemd to apply the above."
    return 0
}

# ProtectSystem=full makes /usr, /boot, /efi and /etc read-only. ProtectSystem=
# strict would make the whole hierarchy read-only (only the kernel API
# filesystems stay as they are), and that would break the panel's own use of
# /tmp. The panel's stores are configurable (XUI_DB_FOLDER, XUI_LOG_FOLDER,
# XUI_BIN_FOLDER), and XUI_MAIN_FOLDER is the folder install.sh/update.sh place
# the files in -- the unit's WorkingDirectory on a stock install, and what a
# relative XUI_BIN_FOLDER is resolved against. So a hard-coded list in the unit
# either misses a relocated store -- the panel then cannot write its own SQLite
# database and sits in a Restart=on-failure loop -- or forces the operator to
# edit a file that every install/update overwrites from the release tarball.
# install.sh and update.sh therefore regenerate the drop-in from the folders
# actually in use, and the unit's own ReadWritePaths only carry the
# plain-install defaults. A relocated store means re-running install or update:
# the drop-in is only written here.
_xui_service_write_paths_dropin() {
    # $1 is the env file to resolve the XUI_* folders from; callers pass nothing
    # and get the OS-specific path the unit itself uses.
    local env_file="${1:-}"
    local dropin_dir dropin temp_file
    local db_folder log_folder bin_folder main_folder
    local path line="" whitespace_paths="" seen_paths="" escaped_path

    if [[ -z "$env_file" ]]; then
        env_file="$(xui_env_file_path)"
    fi
    if [[ -r "$env_file" ]]; then
        set -a
        # shellcheck disable=SC1090
        source "$env_file"
        set +a
    fi

    # XUI_* wins over the script's own default: the unit hands that same env
    # file to the panel through EnvironmentFile=, so these are the folders it
    # will actually use.
    main_folder="${XUI_MAIN_FOLDER:-${xui_folder}}"
    db_folder="${XUI_DB_FOLDER:-/etc/x-ui}"
    log_folder="${XUI_LOG_FOLDER:-/var/log/x-ui}"
    # An empty XUI_BIN_FOLDER resolves to "bin" relative to the panel's working
    # directory, which the unit sets to the main folder.
    bin_folder="${XUI_BIN_FOLDER:-bin}"
    if [[ "$bin_folder" != /* ]]; then
        bin_folder="${main_folder%/}/${bin_folder#./}"
    fi

    for path in "$db_folder" "$log_folder" "$bin_folder" "$main_folder"; do
        [[ "$path" == /* ]] || continue
        # ReadWritePaths= is a whitespace-separated list, and a folder whose
        # name contains whitespace cannot be written into it without relying on
        # quoting. A wrong entry makes systemd reject the whole drop-in and the
        # panel would not start, so leave such a folder out and say so instead.
        if [[ "$path" != "${path//[[:space:]]/}" ]]; then
            whitespace_paths="${whitespace_paths:+$whitespace_paths }$path"
            continue
        fi
        case " $seen_paths " in
            *" $path "*) continue ;;
        esac
        seen_paths="${seen_paths}${seen_paths:+ }$path"
        # systemd expands %-specifiers in unit files, so a folder name carrying
        # a literal % has to be written as %%, or the entry stops naming the
        # folder systemd is meant to keep writable.
        escaped_path="${path//%/%%}"
        line="${line} -${escaped_path}"
    done
    if [[ -n "$whitespace_paths" ]]; then
        echo "Warning: these folders contain whitespace and were left out of" >&2
        echo "         10-xui-sandbox.conf: $whitespace_paths" >&2
        echo "         The panel cannot write to them under the unit's sandbox." >&2
    fi
    line="${line# }"
    [[ -n "$line" ]] || return 1

    dropin_dir="${xui_service}/x-ui.service.d"
    dropin="${dropin_dir}/10-xui-sandbox.conf"
    temp_file="${dropin}.tmp.$$"

    mkdir -p "$dropin_dir" || return 1
    cat > "$temp_file" << EOF
# Regenerated by install.sh/update.sh on every install and update: edits here
# are lost, and the list only reflects the XUI_* variables read from
# ${env_file} at that moment. Re-run install/update after moving a store.
# It lists the folders the panel writes to. Put local additions in their own
# drop-in, for example 20-x-ui-local.conf, which nothing here touches.
[Service]
ReadWritePaths=${line}
ReadWriteDirectories=${line}
EOF
    if [[ "$(_xui_systemd_major_version)" -ge 239 ]]; then
        cat >> "$temp_file" << 'EOF'
# @system-service needs systemd >= 239; on older versions the unknown group
# would leave the panel with a filter it cannot start under (x-ui.service.*).
SystemCallFilter=@system-service
SystemCallErrorNumber=EPERM
EOF
    fi
    if [[ ! -s "$temp_file" ]]; then
        rm -f "$temp_file"
        return 1
    fi
    chmod 644 "$temp_file"
    mv -f "$temp_file" "$dropin" || { rm -f "$temp_file"; return 1; }
    if command -v systemctl > /dev/null 2>&1; then
        systemctl daemon-reload > /dev/null 2>&1 || true
    fi
    return 0
}

# Lands a systemd unit file at ${xui_service}/x-ui.service via a temp file +
# atomic mv, so a failed cp/curl or an interrupted mv never leaves a
# truncated unit file at the live path -- systemd would then fail to parse
# it on the next daemon-reload/start. Same pattern already used for
# /usr/bin/x-ui elsewhere in this script. source_is_url picks cp (from a
# file already extracted from the release tarball) vs curl (GitHub fallback).
_install_xui_service_unit() {
    local source="$1"
    local source_is_url="$2"
    local dest="${xui_service}/x-ui.service"
    local temp_file="${dest}.tmp.$$"

    rm -f "$temp_file"
    if [[ "$source_is_url" == "true" ]]; then
        ${curl_bin} -fLRo "$temp_file" "$source" > /dev/null 2>&1
    else
        cp -f "$source" "$temp_file" > /dev/null 2>&1
    fi
    if [[ $? -ne 0 ]]; then
        rm -f "$temp_file"
        return 1
    fi
    if [[ ! -s "$temp_file" ]]; then
        rm -f "$temp_file"
        return 1
    fi
    mv -f "$temp_file" "$dest"
    if [[ $? -ne 0 ]]; then
        rm -f "$temp_file"
        return 1
    fi
    if ! _xui_service_write_paths_dropin; then
        echo -e "${yellow}Warning: could not refresh ${xui_service}/x-ui.service.d/10-xui-sandbox.conf.${plain}"
        echo -e "${yellow}If XUI_DB_FOLDER or XUI_LOG_FOLDER points outside /etc/x-ui and /var/log/x-ui, the panel may not be able to write to it under ProtectSystem=full.${plain}"
    fi
    _xui_warn_unsupported_hardening
    return 0
}

# Older tags predate some of these files (x-ui.rc arrived in v2.8.4). Serving
# main's copy against an old binary is the mismatch this pinning exists to
# prevent, so probe before the old install is removed and refuse the tag.

# A release tag becomes "latest" before its assets finish uploading;
# downloading in that window 404s. Wait for the asset instead of failing.
wait_for_release_asset() {
    local url="$1" code waited=0
    while true; do
        code=$(${curl_bin} -sIL --retry 3 --connect-timeout 15 -o /dev/null -w '%{http_code}' "$url" 2> /dev/null)
        [[ "$code" == "200" ]] && return 0
        if [[ "$code" != "404" || $waited -ge 360 ]]; then
            _fail "ERROR: Release asset not available: ${url} (HTTP ${code})"
        fi
        echo -e "${yellow}Release asset still uploading, waiting...${plain}"
        sleep 15; waited=$((waited + 15))
    done
}

require_repo_files() {
    local ref="$1" name status
    shift
    [[ "${ref}" == "main" ]] && return 0
    for name in "$@"; do
        status=$(${curl_bin} -sIL --retry 3 --connect-timeout 15 -o /dev/null -w '%{http_code}' "https://raw.githubusercontent.com/${XUI_REPO_OWNER}/${XUI_REPO_NAME}/${ref}/${name}")
        if [[ "${status}" != "200" ]]; then
            _fail "ERROR: ${name} is not available for ${ref} (HTTP ${status}). Update to a release that ships it, or to 'dev-latest'. The current installation is untouched."
        fi
    done
}

# --- Update backup, rollback and health check --------------------------------
# After the new archive is downloaded and checksum-verified, the service is
# stopped and the database + old binary are copied to a timestamped folder
# under the DB folder before anything is replaced. Any failure from that
# point on restores the old binary (and the DB once migrate may have run),
# restarts the service, prints manual rollback commands and exits non-zero,
# so the status file the panel polls never reports success for a
# half-finished update. XUI_UPDATE_BACKUP_KEEP overrides how many backups
# are retained (default 5).
update_backup_dir=""
update_backup_db=""
update_stage="download"
update_backup_keep="${XUI_UPDATE_BACKUP_KEEP:-5}"
if [[ ! "${update_backup_keep}" =~ ^[0-9]+$ ]] || [[ "${update_backup_keep}" -lt 1 ]]; then
    update_backup_keep=5
fi

_db_file_path() {
    echo "${XUI_DB_FOLDER:-/etc/x-ui}/x-ui.db"
}

service_is_active() {
    if [[ $release == "alpine" ]]; then
        rc-service x-ui status > /dev/null 2>&1
    else
        systemctl is-active --quiet x-ui
    fi
}

backup_before_update() {
    local db_folder db_file stamp suffix
    db_folder="${XUI_DB_FOLDER:-/etc/x-ui}"
    db_file="$(_db_file_path)"
    stamp="$(date +%Y%m%d-%H%M%S)"
    update_backup_dir="${db_folder}/backup/update-${stamp}"
    mkdir -p "${update_backup_dir}" || return 1
    # The DB holds credentials and client secrets; keep backups root-only.
    chmod 700 "${db_folder}/backup" "${update_backup_dir}" || return 1
    cp -a "${xui_folder}/x-ui" "${update_backup_dir}/x-ui.bak" || return 1
    # Sidecar binaries too: a failed extraction can leave a half-written
    # xray/mtg next to the restored old panel binary.
    local sidecar
    for sidecar in "${xui_folder}"/bin/xray-linux-* "${xui_folder}"/bin/mtg-linux-*; do
        [[ -f "$sidecar" ]] || continue
        cp -a "$sidecar" "${update_backup_dir}/$(basename "$sidecar").bak" || return 1
    done
    if [[ -f /usr/bin/x-ui ]]; then
        cp -a /usr/bin/x-ui "${update_backup_dir}/x-ui.sh.bak" || return 1
    fi
    if [[ $release == "alpine" ]]; then
        if [[ -f /etc/init.d/x-ui ]]; then
            cp -a /etc/init.d/x-ui "${update_backup_dir}/x-ui.rc.bak" || return 1
        fi
    elif [[ -f "${xui_service}/x-ui.service" ]]; then
        cp -a "${xui_service}/x-ui.service" "${update_backup_dir}/x-ui.service.bak" || return 1
    fi
    if [[ "${XUI_DB_TYPE:-}" == "postgres" ]]; then
        echo -e "${yellow}PostgreSQL database in use; no SQLite file to back up. Use pg_dump if you need a DB rollback point.${plain}"
    elif [[ -f "${db_file}" ]]; then
        cp -a "${db_file}" "${update_backup_dir}/x-ui.db.bak" || return 1
        update_backup_db="${update_backup_dir}/x-ui.db.bak"
        for suffix in -wal -shm; do
            if [[ -f "${db_file}${suffix}" ]]; then
                cp -a "${db_file}${suffix}" "${update_backup_dir}/x-ui.db.bak${suffix}" || return 1
            fi
        done
    else
        echo -e "${red}Database file ${db_file} not found; refusing to update without a backup.${plain}"
        return 1
    fi
    {
        echo "XRPanel update backup taken $(date '+%Y-%m-%d %H:%M:%S %z')"
        echo "Previous version: ${current_xui_version:-unknown}"
        echo "Update target:    ${tag_version:-unknown}"
        echo ""
        echo "Manual rollback:"
        if [[ $release == "alpine" ]]; then
            echo "  rc-service x-ui stop"
        else
            echo "  systemctl stop x-ui"
        fi
        echo "  cp -a ${update_backup_dir}/x-ui.bak ${xui_folder}/x-ui && chmod +x ${xui_folder}/x-ui"
        if [[ -n "${update_backup_db}" ]]; then
            echo "  cp -a ${update_backup_db} ${db_file}"
        fi
        if [[ -f "${update_backup_dir}/x-ui.sh.bak" ]]; then
            echo "  cp -a ${update_backup_dir}/x-ui.sh.bak /usr/bin/x-ui && chmod +x /usr/bin/x-ui"
        fi
        if [[ $release == "alpine" ]]; then
            echo "  rc-service x-ui start"
        else
            echo "  systemctl start x-ui"
        fi
    } > "${update_backup_dir}/rollback.txt" || return 1
    # Prune older backups; names are timestamped so glob order is chronological.
    local backups=() d excess i
    for d in "${db_folder}/backup"/update-*; do
        [[ -d "$d" ]] && backups+=("$d")
    done
    excess=$(( ${#backups[@]} - update_backup_keep ))
    for ((i = 0; i < excess; i++)); do
        rm -rf -- "${backups[i]}"
    done
    echo -e "${green}Backup of previous version (${current_xui_version:-unknown}) saved to ${update_backup_dir}${plain}"
    return 0
}

print_rollback_instructions() {
    [[ -n "${update_backup_dir}" ]] || return 0
    echo -e "${yellow}Backup of the previous version: ${update_backup_dir} (see rollback.txt inside)${plain}"
    echo -e "${yellow}Manual rollback commands:${plain}"
    if [[ $release == "alpine" ]]; then
        echo "  rc-service x-ui stop"
    else
        echo "  systemctl stop x-ui"
    fi
    echo "  cp -a ${update_backup_dir}/x-ui.bak ${xui_folder}/x-ui && chmod +x ${xui_folder}/x-ui"
    if [[ -n "${update_backup_db}" ]]; then
        echo "  cp -a ${update_backup_db} $(_db_file_path)"
    fi
    if [[ -f "${update_backup_dir}/x-ui.sh.bak" ]]; then
        echo "  cp -a ${update_backup_dir}/x-ui.sh.bak /usr/bin/x-ui && chmod +x /usr/bin/x-ui"
    fi
    if [[ $release == "alpine" ]]; then
        echo "  rc-service x-ui start"
    else
        echo "  systemctl start x-ui"
    fi
}

# Failure after the service was stopped: restore the old binary (and the DB
# once migrate may have run -- before that the live DB is untouched and the
# old binary still matches it), restart, print manual commands, exit 1.
fail_with_rollback() {
    local msg="$1" suffix
    echo -e "${red}ERROR: ${msg}${plain}"
    if [[ -z "${update_backup_dir}" || ! -f "${update_backup_dir}/x-ui.bak" ]]; then
        echo -e "${red}No backup available to roll back to; the panel may not start until this is fixed.${plain}"
        exit 1
    fi
    echo -e "${yellow}Rolling back to the previous version (${current_xui_version:-unknown})...${plain}"
    if [[ $release == "alpine" ]]; then
        rc-service x-ui stop > /dev/null 2>&1
    else
        systemctl stop x-ui > /dev/null 2>&1
    fi
    local rollback_ok=1
    mkdir -p "${xui_folder}" || rollback_ok=0
    cp -a "${update_backup_dir}/x-ui.bak" "${xui_folder}/x-ui" && chmod +x "${xui_folder}/x-ui" || rollback_ok=0
    local sidecar_bak sidecar_name
    mkdir -p "${xui_folder}/bin" || rollback_ok=0
    for sidecar_bak in "${update_backup_dir}"/xray-linux-*.bak "${update_backup_dir}"/mtg-linux-*.bak; do
        [[ -f "$sidecar_bak" ]] || continue
        sidecar_name="$(basename "$sidecar_bak" .bak)"
        cp -a "$sidecar_bak" "${xui_folder}/bin/${sidecar_name}" && chmod +x "${xui_folder}/bin/${sidecar_name}" || rollback_ok=0
    done
    if [[ -f "${update_backup_dir}/x-ui.sh.bak" ]]; then
        cp -a "${update_backup_dir}/x-ui.sh.bak" /usr/bin/x-ui && chmod +x /usr/bin/x-ui || rollback_ok=0
    fi
    if [[ -n "${update_backup_db}" ]]; then
        case "${update_stage}" in
            migrated | started | configured)
                cp -a "${update_backup_db}" "$(_db_file_path)" || rollback_ok=0
                for suffix in -wal -shm; do
                    if [[ -f "${update_backup_db}${suffix}" ]]; then
                        cp -a "${update_backup_db}${suffix}" "$(_db_file_path)${suffix}" || rollback_ok=0
                    else
                        rm -f "$(_db_file_path)${suffix}"
                    fi
                done
                ;;
        esac
    fi
    if [[ $release == "alpine" ]]; then
        if [[ -f "${update_backup_dir}/x-ui.rc.bak" ]]; then
            cp -a "${update_backup_dir}/x-ui.rc.bak" /etc/init.d/x-ui && chmod +x /etc/init.d/x-ui || rollback_ok=0
            rc-update add x-ui > /dev/null 2>&1
        fi
        rc-service x-ui start > /dev/null 2>&1
    else
        if [[ -f "${update_backup_dir}/x-ui.service.bak" ]]; then
            cp -a "${update_backup_dir}/x-ui.service.bak" "${xui_service}/x-ui.service" || rollback_ok=0
            systemctl daemon-reload > /dev/null 2>&1
            systemctl enable x-ui > /dev/null 2>&1
        fi
        systemctl start x-ui > /dev/null 2>&1
    fi
    # Give the restored service a moment to come up before judging it.
    local attempt
    for attempt in 1 2 3 4 5; do
        service_is_active && break
        sleep 2
    done
    if [[ "${rollback_ok}" -eq 1 ]] && service_is_active; then
        echo -e "${green}Rollback complete; the previous version is running again.${plain}"
    else
        echo -e "${red}Automatic rollback did not fully succeed; use the manual commands below.${plain}"
    fi
    print_rollback_instructions
    exit 1
}

# Post-update health check: the service must be active and the installed
# binary must report the target version (dev-latest has no fixed version,
# so there any readable version + active service passes).
health_check_after_update() {
    local expected_version="" actual_version="" attempt
    if [[ "${tag_version}" != "dev-latest" ]]; then
        expected_version="${tag_version#v}"
        expected_version="${expected_version%%-*}"
    fi
    for attempt in $(seq 1 20); do
        actual_version=$("${xui_folder}/x-ui" -v 2> /dev/null | tr -d '[:space:]')
        if [[ -n "${expected_version}" && -n "${actual_version}" && "${actual_version}" != "${expected_version}" ]]; then
            echo -e "${red}Health check failed: expected panel version ${expected_version}, binary reports ${actual_version}${plain}"
            return 1
        fi
        if service_is_active && [[ -n "${actual_version}" ]]; then
            echo -e "${green}Health check passed: service active, panel version ${actual_version}${plain}"
            return 0
        fi
        sleep 2
    done
    echo -e "${red}Health check failed: x-ui service is not active after the update (binary version: ${actual_version:-unknown})${plain}"
    return 1
}

update_x-ui() {
    cd ${xui_folder%/x-ui}/ || _fail "ERROR: Cannot enter ${xui_folder%/x-ui}/"
    command -v sha256sum > /dev/null 2>&1 || _fail "ERROR: Command 'sha256sum' not found; cannot verify the release checksum."
    command -v tar > /dev/null 2>&1 || _fail "ERROR: Command 'tar' not found."

    load_xui_env

    if [ -f "${xui_folder}/x-ui" ]; then
        current_xui_version=$(${xui_folder}/x-ui -v 2> /dev/null | tr -d '[:space:]')
        if [[ -z "${current_xui_version}" ]]; then
            _fail "ERROR: Current x-ui binary does not report a version; refusing to update. The current installation is untouched."
        fi
        echo -e "${green}Current x-ui version: ${current_xui_version}${plain}"
    else
        _fail "ERROR: Current x-ui version: unknown"
    fi

    echo -e "${green}Downloading new x-ui version...${plain}"

    # XUI_UPDATE_TAG lets the panel target a specific release tag (e.g. the
    # rolling dev-latest pre-release). Empty keeps the default latest-stable flow.
    if [[ -n "${XUI_UPDATE_TAG}" ]]; then
        tag_version="${XUI_UPDATE_TAG}"
        echo -e "${green}Using update tag: ${tag_version}${plain}"
    else
        # Prefer the web releases/latest redirect (same as install.sh):
        # the unauthenticated API is limited to 60 req/h per IP, and a
        # rate-limited panel host got an empty/garbled tag here, turning
        # the asset download into a 404. API stays as fallback.
        latest_url=$(${curl_bin} -sSLI -o /dev/null -w '%{url_effective}' --retry 5 --retry-delay 3 --connect-timeout 15 --max-time 60 "https://github.com/${XUI_REPO_OWNER}/${XUI_REPO_NAME}/releases/latest" 2> /dev/null)
        tag_version=${latest_url##*/tag/}
        if [[ "$tag_version" == "$latest_url" || -z "$tag_version" || "$tag_version" == "latest" ]]; then
            tag_version=$(${curl_bin} -Ls "https://api.github.com/repos/${XUI_REPO_OWNER}/${XUI_REPO_NAME}/releases/latest" 2> /dev/null | grep '"tag_name":' | sed -E 's/.*"([^"]+)".*/\1/')
        fi
        if [[ ! -n "$tag_version" ]]; then
            _fail "ERROR: Failed to fetch x-ui version, it may be due to GitHub API restrictions, please try it later"
        fi
    fi
    echo -e "Got x-ui latest version: ${tag_version}, beginning the installation..."
    # x-ui.rc and the unit files must come from the binary's own release; only the
    # rolling dev build tracks main. x-ui.sh ships in the archive and needs no GitHub check.
    script_ref="${tag_version}"
    if [[ "${tag_version}" == "dev-latest" ]]; then
        script_ref="main"
    fi
    # The unit files are only fetched when the release tarball lacks them, so
    # they are checked at that point instead of here.
    [[ $release == "alpine" ]] && require_repo_files "${script_ref}" "x-ui.rc"
    wait_for_release_asset "https://github.com/${XUI_REPO_OWNER}/${XUI_REPO_NAME}/releases/download/${tag_version}/x-ui-linux-$(arch).tar.gz"
    ${curl_bin} -fLRo ${xui_folder}-linux-$(arch).tar.gz https://github.com/${XUI_REPO_OWNER}/${XUI_REPO_NAME}/releases/download/${tag_version}/x-ui-linux-$(arch).tar.gz 2> /dev/null
    if [[ $? -ne 0 ]]; then
        _fail "ERROR: Failed to download x-ui, please be sure that your server can access GitHub"
    fi
    if [[ ! -s ${xui_folder}-linux-$(arch).tar.gz ]]; then
        rm ${xui_folder}-linux-$(arch).tar.gz -f > /dev/null 2>&1
        _fail "ERROR: Downloaded x-ui release archive is empty, please be sure that your server can access GitHub"
    fi
    # Releases publish <asset>.sha256 next to each archive. A mismatch, a
    # failed sidecar download or a missing sidecar (404) all abort the
    # update: an unverified archive is never installed. That means releases
    # predating the sidecar can no longer be update targets.
    archive="${xui_folder}-linux-$(arch).tar.gz"
    rm -f "${archive}.sha256"
    sidecar_code=$(${curl_bin} -sL --retry 3 --retry-delay 3 --connect-timeout 15 --max-time 60 -o "${archive}.sha256" -w '%{http_code}' "https://github.com/${XUI_REPO_OWNER}/${XUI_REPO_NAME}/releases/download/${tag_version}/x-ui-linux-$(arch).tar.gz.sha256" 2> /dev/null)
    if [[ "${sidecar_code}" == "200" ]]; then
        expected_sha256=$(awk 'NR == 1 {print $1}' "${archive}.sha256")
        actual_sha256=$(sha256sum "${archive}" | awk '{print $1}')
        rm -f "${archive}.sha256"
        if [[ ! "${expected_sha256}" =~ ^[0-9a-f]{64}$ || "${expected_sha256}" != "${actual_sha256}" ]]; then
            rm -f "${archive}"
            _fail "ERROR: Checksum mismatch for $(basename "${archive}"): expected ${expected_sha256:-<none>}, got ${actual_sha256}"
        fi
        echo -e "${green}Checksum verified: ${actual_sha256}${plain}"
    elif [[ "${sidecar_code}" == "404" ]]; then
        rm -f "${archive}.sha256" "${archive}"
        _fail "ERROR: No checksum published for ${tag_version} (HTTP 404); refusing to install an unverified archive. The current installation is untouched."
    else
        rm -f "${archive}.sha256" "${archive}"
        _fail "ERROR: Failed to download the checksum for x-ui-linux-$(arch).tar.gz (HTTP ${sidecar_code})"
    fi

    # Download everything before x-ui stops, because its Xray and any panel egress bridge
    # stop with it. Alpine's init script is the only file the archive lacks.
    if [[ $release == "alpine" ]]; then
        echo -e "${green}Downloading startup unit x-ui.rc...${plain}"
        xui_rc_temp="/etc/init.d/x-ui.tmp.$$"
        rm -f "${xui_rc_temp}"
        ${curl_bin} -fLRo "${xui_rc_temp}" "https://raw.githubusercontent.com/${XUI_REPO_OWNER}/${XUI_REPO_NAME}/${script_ref}/x-ui.rc" > /dev/null 2>&1
        if [[ $? -ne 0 ]]; then
            rm -f "${xui_rc_temp}" "${archive}"
            _fail "ERROR: Failed to download startup unit x-ui.rc, please be sure that your server can access GitHub"
        fi
        if [[ ! -s "${xui_rc_temp}" ]]; then
            rm -f "${xui_rc_temp}" "${archive}"
            _fail "ERROR: Downloaded startup unit x-ui.rc is empty, please be sure that your server can access GitHub"
        fi
    fi

    if [[ -e ${xui_folder}/ ]]; then
        echo -e "${green}Stopping x-ui...${plain}"
        if [[ $release == "alpine" ]]; then
            if [ ! -f "/etc/init.d/x-ui" ]; then
                rm x-ui-linux-$(arch).tar.gz -f > /dev/null 2>&1
                _fail "ERROR: x-ui service unit not installed."
            fi
            rc-service x-ui stop > /dev/null 2>&1
        else
            if [ ! -f "${xui_service}/x-ui.service" ]; then
                rm x-ui-linux-$(arch).tar.gz -f > /dev/null 2>&1
                _fail "ERROR: x-ui systemd unit not installed."
            fi
            systemctl stop x-ui > /dev/null 2>&1
        fi
        if service_is_active; then
            rm -f "${archive}"
            _fail "ERROR: x-ui service is still running after stop; refusing to replace files under a live panel. The current installation is untouched."
        fi
        update_stage="stopped"
        # Back up DB + old binary before anything is replaced. On failure,
        # restart the old panel and abort -- never update without a backup.
        if ! backup_before_update; then
            echo -e "${red}ERROR: Failed to back up the current installation; aborting the update.${plain}"
            if [[ $release == "alpine" ]]; then
                rc-service x-ui start > /dev/null 2>&1
            else
                systemctl start x-ui > /dev/null 2>&1
            fi
            rm -f "${archive}"
            exit 1
        fi
        if [[ $release == "alpine" ]]; then
            rc-update del x-ui > /dev/null 2>&1
            echo -e "${green}Removing old service unit version...${plain}"
            rm -f /etc/init.d/x-ui > /dev/null 2>&1
        else
            systemctl disable x-ui > /dev/null 2>&1
            echo -e "${green}Removing old systemd unit version...${plain}"
            rm ${xui_service}/x-ui.service -f > /dev/null 2>&1
            systemctl daemon-reload > /dev/null 2>&1
        fi
        # Kill any leftover mtg (MTProto) sidecars. x-ui runs them outside its own
        # lifecycle, so on Linux a stale one can survive the stop and keep holding
        # an inbound port with an outdated secret, silently breaking new clients.
        # The new panel respawns a clean mtg per inbound on next start.
        pkill -f 'mtg-linux-[^ ]* run ' > /dev/null 2>&1 || true
        pkill -f 'tuic-server.*-c .*bin/tuic/tuic_[0-9]+\.json' > /dev/null 2>&1 || true
        echo -e "${green}Removing old x-ui version...${plain}"
        rm ${xui_folder} -f > /dev/null 2>&1
        rm ${xui_folder}/x-ui.service -f > /dev/null 2>&1
        rm ${xui_folder}/x-ui.service.debian -f > /dev/null 2>&1
        rm ${xui_folder}/x-ui.service.arch -f > /dev/null 2>&1
        rm ${xui_folder}/x-ui.service.rhel -f > /dev/null 2>&1
        rm ${xui_folder}/x-ui -f > /dev/null 2>&1
        rm ${xui_folder}/x-ui.sh -f > /dev/null 2>&1
        echo -e "${green}Removing old mtg version...${plain}"
        rm ${xui_folder}/bin/mtg-linux-$(arch) -f > /dev/null 2>&1
        echo -e "${green}Removing old xray version...${plain}"
        rm ${xui_folder}/bin/xray-linux-$(arch) -f > /dev/null 2>&1
        echo -e "${green}Removing old README and LICENSE file...${plain}"
        rm ${xui_folder}/bin/README.md -f > /dev/null 2>&1
        rm ${xui_folder}/bin/LICENSE -f > /dev/null 2>&1
        rm ${xui_folder}/bin/tuic-server -f > /dev/null 2>&1
        rm ${xui_folder}/bin/tuic -rf > /dev/null 2>&1
    else
        rm x-ui-linux-$(arch).tar.gz -f > /dev/null 2>&1
        _fail "ERROR: x-ui not installed."
    fi

    if [[ -e ${xui_folder}/x-ui ]]; then
        fail_with_rollback "Old x-ui binary could not be removed."
    fi
    update_stage="replaced"
    echo -e "${green}Installing new x-ui version...${plain}"
    tar zxvf x-ui-linux-$(arch).tar.gz > /dev/null 2>&1
    if [[ $? -ne 0 ]]; then
        rm x-ui-linux-$(arch).tar.gz -f > /dev/null 2>&1
        fail_with_rollback "Failed to extract the x-ui release archive."
    fi
    rm x-ui-linux-$(arch).tar.gz -f > /dev/null 2>&1
    cd x-ui > /dev/null 2>&1
    if [[ $? -ne 0 || ! -s x-ui ]]; then
        fail_with_rollback "Extracted x-ui archive is missing the x-ui binary."
    fi
    chmod +x x-ui > /dev/null 2>&1 || fail_with_rollback "Failed to make the new x-ui binary executable."

    # Check the system's architecture and rename the file accordingly.
    # The panel binary maps GOARCH=arm to "arm32" (internal/xray/process.go),
    # so the Xray binary must be named xray-linux-arm32; mtg keeps plain "arm".
    if [[ $(arch) == "armv5" || $(arch) == "armv6" || $(arch) == "armv7" ]]; then
        mv bin/xray-linux-$(arch) bin/xray-linux-arm32 > /dev/null 2>&1 || fail_with_rollback "Failed to rename the Xray binary for ARM."
        chmod +x bin/xray-linux-arm32 > /dev/null 2>&1 || fail_with_rollback "Failed to make the Xray binary executable."
        if [[ -f bin/mtg-linux-$(arch) ]]; then
            mv bin/mtg-linux-$(arch) bin/mtg-linux-arm > /dev/null 2>&1 || fail_with_rollback "Failed to rename the mtg binary for ARM."
            chmod +x bin/mtg-linux-arm > /dev/null 2>&1 || fail_with_rollback "Failed to make the mtg binary executable."
        fi
    fi

    chmod +x x-ui > /dev/null 2>&1 || fail_with_rollback "Failed to make the new x-ui binary executable."
    if [[ -f bin/xray-linux-$(arch) ]]; then
        chmod +x bin/xray-linux-$(arch) > /dev/null 2>&1 || fail_with_rollback "Failed to make the Xray binary executable."
    fi
    if [[ -f bin/mtg-linux-arm ]]; then
        chmod +x bin/mtg-linux-arm > /dev/null 2>&1 || fail_with_rollback "Failed to make the mtg binary executable."
    elif [[ -f bin/mtg-linux-$(arch) ]]; then
        chmod +x bin/mtg-linux-$(arch) > /dev/null 2>&1 || fail_with_rollback "Failed to make the mtg binary executable."
    fi

    # The archive's x-ui.sh is built from the same commit as the binary.
    echo -e "${green}Installing x-ui.sh script...${plain}"
    local xui_script_temp="/usr/bin/x-ui-temp.$$"
    if [[ ! -s x-ui.sh ]]; then
        fail_with_rollback "Extracted x-ui archive is missing x-ui.sh."
    fi
    if ! cp -f x-ui.sh "${xui_script_temp}" || ! mv -f "${xui_script_temp}" /usr/bin/x-ui; then
        rm -f "${xui_script_temp}"
        fail_with_rollback "Failed to install x-ui.sh script."
    fi

    chmod +x ${xui_folder}/x-ui.sh > /dev/null 2>&1 || fail_with_rollback "Failed to make x-ui.sh executable."
    chmod +x /usr/bin/x-ui > /dev/null 2>&1 || fail_with_rollback "Failed to make /usr/bin/x-ui executable."
    mkdir -p /var/log/x-ui > /dev/null 2>&1 || echo -e "${yellow}Warning: could not create /var/log/x-ui.${plain}"

    echo -e "${green}Changing owner...${plain}"
    chown -R root:root ${xui_folder} > /dev/null 2>&1 || echo -e "${yellow}Warning: chown of ${xui_folder} failed.${plain}"

    if [ -f "${xui_folder}/bin/config.json" ]; then
        echo -e "${green}Changing on config file permissions...${plain}"
        chmod 640 ${xui_folder}/bin/config.json > /dev/null 2>&1
    fi

    # Finish the schema/data migrations before the service starts, so the service and
    # config_after_update's CLI calls never run them on the same database at once (#6728).
    echo -e "${green}Migrating database...${plain}"
    update_stage="migrated"
    if ! "${xui_folder}/x-ui" migrate; then
        fail_with_rollback "Database migration with the new binary failed."
    fi

    if [[ $release == "alpine" ]]; then
        echo -e "${green}Installing startup unit x-ui.rc...${plain}"
        mv -f "${xui_rc_temp}" /etc/init.d/x-ui
        if [[ $? -ne 0 ]]; then
            rm -f "${xui_rc_temp}"
            fail_with_rollback "Failed to install startup unit x-ui.rc."
        fi
        chmod +x /etc/init.d/x-ui > /dev/null 2>&1 || fail_with_rollback "Failed to make x-ui.rc executable."
        chown root:root /etc/init.d/x-ui > /dev/null 2>&1
        rc-update add x-ui > /dev/null 2>&1 || fail_with_rollback "Failed to enable the x-ui service (rc-update add)."
        rc-service x-ui start > /dev/null 2>&1 || fail_with_rollback "Failed to start the x-ui service."
        update_stage="started"
    else
        if [ -f "x-ui.service" ]; then
            echo -e "${green}Installing systemd unit...${plain}"
            if ! _install_xui_service_unit "x-ui.service" "false"; then
                fail_with_rollback "Failed to copy x-ui.service."
            fi
        else
            service_installed=false
            case "${release}" in
                ubuntu | debian | armbian)
                    if [ -f "x-ui.service.debian" ]; then
                        echo -e "${green}Installing debian-like systemd unit...${plain}"
                        if _install_xui_service_unit "x-ui.service.debian" "false"; then
                            service_installed=true
                        fi
                    fi
                    ;;
                arch | manjaro | parch)
                    if [ -f "x-ui.service.arch" ]; then
                        echo -e "${green}Installing arch-like systemd unit...${plain}"
                        if _install_xui_service_unit "x-ui.service.arch" "false"; then
                            service_installed=true
                        fi
                    fi
                    ;;
                *)
                    if [ -f "x-ui.service.rhel" ]; then
                        echo -e "${green}Installing rhel-like systemd unit...${plain}"
                        if _install_xui_service_unit "x-ui.service.rhel" "false"; then
                            service_installed=true
                        fi
                    fi
                    ;;
            esac

            # If service file not found in tar.gz, download from GitHub
            if [ "$service_installed" = false ]; then
                echo -e "${yellow}Service files not found in tar.gz, downloading from GitHub...${plain}"
                case "${release}" in
                    ubuntu | debian | armbian)
                        service_unit_url="https://raw.githubusercontent.com/${XUI_REPO_OWNER}/${XUI_REPO_NAME}/${script_ref}/x-ui.service.debian"
                        ;;
                    arch | manjaro | parch)
                        service_unit_url="https://raw.githubusercontent.com/${XUI_REPO_OWNER}/${XUI_REPO_NAME}/${script_ref}/x-ui.service.arch"
                        ;;
                    *)
                        service_unit_url="https://raw.githubusercontent.com/${XUI_REPO_OWNER}/${XUI_REPO_NAME}/${script_ref}/x-ui.service.rhel"
                        ;;
                esac

                if ! _install_xui_service_unit "$service_unit_url" "true"; then
                    fail_with_rollback "Failed to install x-ui.service from GitHub (${script_ref}) -- the release tarball did not ship one either."
                fi
            fi
        fi
        chown root:root ${xui_service}/x-ui.service > /dev/null 2>&1
        chmod 644 ${xui_service}/x-ui.service > /dev/null 2>&1
        systemctl daemon-reload > /dev/null 2>&1 || fail_with_rollback "systemctl daemon-reload failed."
        systemctl enable x-ui > /dev/null 2>&1 || fail_with_rollback "Failed to enable the x-ui service."
        systemctl start x-ui > /dev/null 2>&1 || fail_with_rollback "Failed to start the x-ui service."
        update_stage="started"
    fi

    update_stage="configured"
    if ! config_after_update; then
        fail_with_rollback "Post-update configuration failed."
    fi
    if ! health_check_after_update; then
        fail_with_rollback "Post-update health check failed."
    fi

    # IP Limit relies on fail2ban; install + configure it now so the feature
    # works out of the box on update too (no-op when XUI_ENABLE_FAIL2BAN=false).
    # Never fatal.
    setup_fail2ban

    echo -e "${green}x-ui ${tag_version}${plain} updating finished, it is running now..."
    if [[ -n "${update_backup_dir}" ]]; then
        echo -e "${green}Previous version backup kept at ${update_backup_dir} (rollback.txt inside has the restore commands).${plain}"
    fi
    echo -e ""
    echo -e "┌───────────────────────────────────────────────────────┐
│  ${blue}x-ui control menu usages (subcommands):${plain}              │
│                                                       │
│  ${blue}x-ui${plain}              - Admin Management Script          │
│  ${blue}x-ui start${plain}        - Start                            │
│  ${blue}x-ui stop${plain}         - Stop                             │
│  ${blue}x-ui restart${plain}      - Restart                          │
│  ${blue}x-ui status${plain}       - Current Status                   │
│  ${blue}x-ui settings${plain}     - Current Settings                 │
│  ${blue}x-ui enable${plain}       - Enable Autostart on OS Startup   │
│  ${blue}x-ui disable${plain}      - Disable Autostart on OS Startup  │
│  ${blue}x-ui log${plain}          - Check logs                       │
│  ${blue}x-ui banlog${plain}       - Check Fail2ban ban logs          │
│  ${blue}x-ui update${plain}       - Update                           │
│  ${blue}x-ui legacy${plain}       - Legacy version                   │
│  ${blue}x-ui install${plain}      - Install                          │
│  ${blue}x-ui uninstall${plain}    - Uninstall                        │
└───────────────────────────────────────────────────────┘"
}

echo -e "${green}Running...${plain}"
require_writable_update_paths
install_base || echo -e "${yellow}Warning: dependency installation reported errors; continuing if the required tools are present.${plain}"
update_x-ui $1
