#!/bin/bash
# H15: pipefail so a failed curl/apt/... on the left of a pipeline is
# not masked by the last command succeeding. Deliberately NOT
# `set -e`: this is an interactive/best-effort script (menus, probes
# whose failure is an expected answer, explicit checks + traps
# everywhere) — a global set -e would exit mid-menu on the first
# expected failure. Critical paths check their results explicitly.
set -o pipefail

red='\033[0;31m'
green='\033[0;32m'
blue='\033[0;34m'
yellow='\033[0;33m'
plain='\033[0m'

# Release source (override with env vars to point at another fork):
#   XUI_REPO_OWNER is the GitHub username/org that owns the fork's public
#   releases repository; the default below is the real one. Export
#   XUI_REPO_OWNER=<username> only to install from a different fork.
XUI_REPO_OWNER="${XUI_REPO_OWNER:=weeeeili}"
XUI_REPO_NAME="${XUI_REPO_NAME:=CX-3XUI-Releases}"

xui_folder="${XUI_MAIN_FOLDER:=/usr/local/x-ui}"
xui_service="${XUI_SERVICE:=/etc/systemd/system}"
# Overridable only so the rollback path can be exercised against a fake
# installation tree in tests; production defaults are unchanged.
xui_bin_path="${XUI_BIN_PATH:-/usr/bin/x-ui}"
xui_initd_path="${XUI_INITD_PATH:-/etc/init.d/x-ui}"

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
# TERM/INT after the service was stopped must roll back, not just exit:
# exiting there left a half-swapped installation with the panel down.
# Before the stop point (download/verify) a plain exit is safe because
# nothing has been touched yet. Power loss cannot trap; the update
# journal + staging swap + next-run recovery cover that window.
_update_interrupted() {
    local code="$1"
    trap - TERM INT
    # No orphaned children (curl/systemctl helpers) after we exit.
    local child
    for child in $(jobs -p); do
        kill "${child}" > /dev/null 2>&1 || true
    done
    if [[ -n "${update_backup_dir:-}" && -d "${update_backup_dir:-}" && "${update_stage:-download}" != "download" && "${update_stage:-}" != "done" ]]; then
        fail_with_rollback "Update interrupted by signal ${code}; rolling back."
    fi
    exit "${code}"
}
trap '_update_interrupted 143' TERM
trap '_update_interrupted 130' INT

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
        *) echo -e "${red}Unsupported CPU architecture: $(uname -m)${plain}" >&2; return 1 ;;
    esac
}

arch_value="$(arch)" || _fail "ERROR: Unsupported CPU architecture: $(uname -m)"
echo "Arch: ${arch_value}"

gen_random_string() {
    local length="$1"
    openssl rand -base64 $((length * 2)) \
        | tr -dc 'a-zA-Z0-9' \
        | head -c "$length"
}

xui_env_file_path() {
    if [[ -n "${XUI_ENV_FILE:-}" ]]; then
        echo "${XUI_ENV_FILE}"
        return 0
    fi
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

# Unified maintenance lock: backup/import/panel-update in the Go panel
# and install/update/uninstall here all flock the same file beside the
# database, so they can never overlap. The panel launches update.sh
# while holding the lock and sets XUI_MAINT_LOCK_WAIT so this script
# waits for the panel to release after launch; a manual run fails fast.
acquire_maintenance_lock() {
    local lock_dir="${XUI_DB_FOLDER:-/etc/x-ui}"
    local wait_s="${XUI_MAINT_LOCK_WAIT:-0}"
    [[ "${wait_s}" =~ ^[0-9]+$ ]] || wait_s=0
    mkdir -p "${lock_dir}" 2> /dev/null || true
    exec 9> "${lock_dir}/.x-ui-maintenance.lock" || _fail "ERROR: Cannot open the maintenance lock file in ${lock_dir}."
    if command -v flock > /dev/null 2>&1; then
        if ! flock -w "${wait_s}" 9; then
            _fail "ERROR: Another maintenance operation (backup, import, install or update) is in progress; wait for it to finish and retry."
        fi
        return 0
    fi
    # Fallback without flock: atomic mkdir lock with owner PID + stale
    # detection (a dead owner's lock is reclaimed).
    local lock_d="${lock_dir}/.x-ui-maintenance.lock.d" waited=0 owner=""
    while ! mkdir "${lock_d}" 2> /dev/null; do
        owner="$(cat "${lock_d}/pid" 2> /dev/null)"
        if [[ -n "${owner}" ]] && ! kill -0 "${owner}" 2> /dev/null; then
            # Atomic reclaim via rename: rm -rf raced two waiters —
            # one recreated the lock, the other deleted the new
            # owner's lock, and both ran concurrently.
            if mv "${lock_d}" "${lock_d}.stale.$$" 2> /dev/null; then
                rm -rf "${lock_d}.stale.$$"
            fi
            continue
        fi
        if [[ "${waited}" -ge "${wait_s}" ]]; then
            _fail "ERROR: Another maintenance operation (backup, import, install or update) is in progress; wait for it to finish and retry."
        fi
        sleep 1; waited=$((waited + 1))
    done
    echo $$ > "${lock_d}/pid"
    trap '[[ "$(cat "'"${lock_d}"'/pid" 2> /dev/null)" == "$$" ]] && rm -rf "'"${lock_d}"'"; _report_update_exit' EXIT
}

# Update journal: records stage + backup dir before the swap so a power
# loss mid-update is detected and rolled back on the next run instead of
# leaving a half-swapped folder nobody knows the state of.
update_journal_file() {
    echo "${XUI_DB_FOLDER:-/etc/x-ui}/update-journal.env"
}

write_update_journal() {
    local journal
    journal="$(update_journal_file)"
    mkdir -p "$(dirname "${journal}")" 2> /dev/null || return 1
    {
        printf 'stage=%s\n' "${update_stage:-download}"
        printf 'backup_dir=%s\n' "${update_backup_dir:-}"
        printf 'target=%s\n' "${tag_version:-}"
        printf 'main_folder=%s\n' "${xui_folder}"
    } > "${journal}.tmp.$$" 2> /dev/null && chmod 600 "${journal}.tmp.$$" && { sync "${journal}.tmp.$$" 2> /dev/null || sync 2> /dev/null || true; } && mv -f "${journal}.tmp.$$" "${journal}" && { sync "$(dirname "${journal}")" 2> /dev/null || true; } || {
        rm -f "${journal}.tmp.$$"
        echo -e "${red}ERROR: Could not write the update journal ${journal}; a power loss now would leave no recovery record.${plain}" >&2
        return 1
    }
    # Read back: a journal that does not contain this stage/backup
    # is not a recovery record.
    [[ "$(journal_value stage)" == "${update_stage:-download}" ]] || return 1
    return 0
}

# journal_or_rollback <stage>: record the stage durably or roll
# back. Continuing past a failed journal write silently removed
# the power-loss recovery the journal exists for.
journal_or_rollback() {
    update_stage="$1"
    if ! write_update_journal; then
        fail_with_rollback "Could not write the update journal at stage ${update_stage}."
    fi
}

clear_update_journal() {
    rm -f "$(update_journal_file)"
}

journal_value() {
    local key="$1" journal
    journal="$(update_journal_file)"
    [[ -r "${journal}" ]] || return 0
    grep -E "^${key}=" "${journal}" 2> /dev/null | tail -n 1 | cut -d= -f2-
}


install_base() {
    echo -e "${green}Updating and install dependency packages...${plain}"
    case "${release}" in
        ubuntu | debian | armbian)
            apt-get update > /dev/null 2>&1 && apt-get install -y -q cron curl tar tzdata socat openssl util-linux coreutils iproute2 > /dev/null 2>&1
            ;;
        fedora | amzn | virtuozzo | rhel | almalinux | rocky | ol)
            dnf makecache -y > /dev/null 2>&1 && dnf install -y -q cronie curl tar tzdata socat openssl util-linux coreutils iproute > /dev/null 2>&1
            ;;
        centos)
            if [[ "${VERSION_ID}" =~ ^7 ]]; then
                yum makecache -y > /dev/null 2>&1 && yum install -y -q cronie curl tar tzdata socat openssl util-linux coreutils iproute > /dev/null 2>&1
            else
                dnf makecache -y > /dev/null 2>&1 && dnf install -y -q cronie curl tar tzdata socat openssl util-linux coreutils iproute > /dev/null 2>&1
            fi
            ;;
        arch | manjaro | parch)
            pacman -Sy --noconfirm cronie curl tar tzdata socat openssl util-linux coreutils iproute2 > /dev/null 2>&1
            ;;
        opensuse-tumbleweed | opensuse-leap)
            zypper refresh > /dev/null 2>&1 && zypper -q install -y cron curl tar timezone socat openssl > /dev/null 2>&1
            ;;
        alpine)
            apk update > /dev/null 2>&1 && apk add dcron curl tar tzdata socat openssl util-linux coreutils iproute2 > /dev/null 2>&1
            ;;
        *)
            apt-get update > /dev/null 2>&1 && apt install -y -q cron curl tar tzdata socat openssl util-linux coreutils iproute2 > /dev/null 2>&1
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

    if [[ ! -x "${xui_bin_path}" ]]; then
        echo -e "${yellow}x-ui CLI not found; skipping Fail2ban auto-setup.${plain}"
        return 0
    fi

    # Scripts older than v3.4.0 have no setup-fail2ban and exit 0 from the
    # usage banner, which would read as success here.
    if ! grep -q '"setup-fail2ban")' "${xui_bin_path}"; then
        echo -e "${yellow}This x-ui.sh predates 'x-ui setup-fail2ban'; skipping Fail2ban auto-setup.${plain}"
        return 0
    fi

    echo -e "${green}Setting up Fail2ban for the IP Limit feature...${plain}"
    if "${xui_bin_path}" setup-fail2ban; then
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
    for dir in "${xui_folder%/*}" "$(dirname "${xui_bin_path}")"; do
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
    # Custom XUI_MAIN_FOLDER: the shipped unit hardcodes
    # /usr/local/x-ui in WorkingDirectory/ExecStart, so without this
    # drop-in a relocated install's service points at a folder that
    # does not exist and never starts. Regenerated alongside the
    # sandbox drop-in; removed again when back on the default folder.
    local main_dropin="${dropin_dir}/15-xui-main-folder.conf"
    if [[ "${main_folder}" != "/usr/local/x-ui" ]]; then
        local main_temp="${main_dropin}.tmp.$$"
        cat > "$main_temp" << EOF
# Regenerated by install.sh/update.sh: XUI_MAIN_FOLDER is not the
# default /usr/local/x-ui, so the unit must run from there.
[Service]
WorkingDirectory=${main_folder}
ExecStart=
ExecStart=${main_folder}/x-ui
Environment=XUI_MAIN_FOLDER=${main_folder}
EOF
        chmod 644 "$main_temp"
        mv -f "$main_temp" "$main_dropin" || { rm -f "$main_temp"; return 1; }
    else
        rm -f "$main_dropin"
    fi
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
        ${curl_bin} -fLR --retry 5 --retry-all-errors --retry-delay 3 --connect-timeout 15 --max-time 120 -o "$temp_file" "$source" > /dev/null 2>&1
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
        code=$(${curl_bin} -sIL --retry 3 --connect-timeout 15 --max-time 60 -o /dev/null -w '%{http_code}' "$url" 2> /dev/null)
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
        status=$(${curl_bin} -sIL --retry 3 --connect-timeout 15 --max-time 60 -o /dev/null -w '%{http_code}' "https://raw.githubusercontent.com/${XUI_REPO_OWNER}/${XUI_REPO_NAME}/${ref}/${name}")
        if [[ "${status}" != "200" ]]; then
            _fail "ERROR: ${name} is not available for ${ref} (HTTP ${status}). Update to a release that ships it. The current installation is untouched."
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
# are retained (default 2: each backup holds a plaintext copy of the whole
# database, root-only 0700, so retention is kept short on purpose).
update_backup_dir=""
update_backup_db=""
update_stage="download"
update_backup_keep="${XUI_UPDATE_BACKUP_KEEP:-2}"
if [[ ! "${update_backup_keep}" =~ ^[0-9]+$ ]] || [[ "${update_backup_keep}" -lt 1 ]]; then
    update_backup_keep=2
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

# check_disk_space <dir> <need_kb>: refuse to start (or continue) an update
# that would run the disk dry mid-extraction. Unknown free space (df
# unavailable/unparsable) does not block.
check_disk_space() {
    local dir="$1" need_kb="$2" avail_kb
    avail_kb=$(df -Pk "${dir}" 2> /dev/null | awk 'NR == 2 {print $4}')
    [[ "${avail_kb}" =~ ^[0-9]+$ ]] || return 0
    if [[ "${avail_kb}" -lt "${need_kb}" ]]; then
        echo -e "${red}Not enough free disk space in ${dir}: need at least $((need_kb / 1024)) MiB, have $((avail_kb / 1024)) MiB. The current installation is untouched.${plain}"
        return 1
    fi
    return 0
}

# prune_update_backups keeps the newest XUI_UPDATE_BACKUP_KEEP backups
# and deletes any older than XUI_UPDATE_BACKUP_MAX_AGE_DAYS (default 30):
# each holds a plaintext database copy, so "kept forever because no newer
# update ran" is not acceptable retention.
prune_update_backups() {
    local db_folder="${XUI_DB_FOLDER:-/etc/x-ui}"
    local max_age_days="${XUI_UPDATE_BACKUP_MAX_AGE_DAYS:-30}"
    [[ "${max_age_days}" =~ ^[0-9]+$ ]] || max_age_days=30
    local backups=() d excess i now mtime
    for d in "${db_folder}/backup"/update-*; do
        [[ -d "$d" ]] && backups+=("$d")
    done
    excess=$(( ${#backups[@]} - update_backup_keep ))
    for ((i = 0; i < excess; i++)); do
        rm -rf -- "${backups[i]}"
    done
    now=$(date +%s)
    for d in "${backups[@]}"; do
        [[ -d "$d" ]] || continue
        mtime=$(stat -c %Y "$d" 2> /dev/null || stat -f %m "$d" 2> /dev/null || echo "${now}")
        if [[ "${mtime}" =~ ^[0-9]+$ ]] && [[ $((now - mtime)) -gt $((max_age_days * 86400)) ]]; then
            # Never delete the backup this run just took / is using.
            [[ "$d" == "${update_backup_dir}" ]] && continue
            rm -rf -- "$d"
        fi
    done
}

backup_before_update() {
    local db_folder db_file stamp suffix
    db_folder="${XUI_DB_FOLDER:-/etc/x-ui}"
    db_file="$(_db_file_path)"
    stamp="$(date +%Y%m%d-%H%M%S)-$$"
    update_backup_dir="${db_folder}/backup/update-${stamp}"
    mkdir -p "${update_backup_dir}" || return 1
    # The DB holds credentials and client secrets; keep backups root-only.
    chmod 700 "${db_folder}/backup" "${update_backup_dir}" || return 1
    cp -a "${xui_folder}/x-ui" "${update_backup_dir}/x-ui.bak" || return 1
    # The whole folder is moved into the backup at swap time
    # (old-folder/); these copies cover the pieces outside it.
    if [[ -f "${xui_bin_path}" ]]; then
        cp -a "${xui_bin_path}" "${update_backup_dir}/x-ui.sh.bak" || return 1
    fi
    if [[ $release == "alpine" ]]; then
        if [[ -f "${xui_initd_path}" ]]; then
            cp -a "${xui_initd_path}" "${update_backup_dir}/x-ui.rc.bak" || return 1
        fi
    elif [[ -f "${xui_service}/x-ui.service" ]]; then
        cp -a "${xui_service}/x-ui.service" "${update_backup_dir}/x-ui.service.bak" || return 1
    fi
    # Env file + generated drop-ins: a rollback that restores the binary
    # but leaves the new unit/drop-ins/env behind is not a rollback.
    local env_file dropin
    env_file="$(xui_env_file_path)"
    if [[ -f "${env_file}" ]]; then
        cp -a "${env_file}" "${update_backup_dir}/x-ui.env.bak" || return 1
    fi
    for dropin in "${xui_service}/x-ui.service.d/10-xui-sandbox.conf" "${xui_service}/x-ui.service.d/15-xui-main-folder.conf"; do
        if [[ -f "${dropin}" ]]; then
            cp -a "${dropin}" "${update_backup_dir}/$(basename "${dropin}").bak" || return 1
        fi
    done
    if [[ "${XUI_DB_TYPE:-}" == "postgres" || "${XUI_DB_TYPE:-}" == "postgresql" || "${XUI_DB_TYPE:-}" == "pg" ]]; then
        # PostgreSQL gets a real rollback point too (previously: a warning
        # and no way back). No pg_dump / no DSN / dump failure = no update.
        if ! command -v pg_dump > /dev/null 2>&1; then
            echo -e "${red}PostgreSQL database in use but pg_dump is not installed; refusing to update without a database rollback point. Install the postgresql-client package first.${plain}"
            return 1
        fi
        if [[ -z "${XUI_DB_DSN:-}" ]]; then
            echo -e "${red}XUI_DB_TYPE=postgres but XUI_DB_DSN is empty; refusing to update without a database rollback point.${plain}"
            return 1
        fi
        echo -e "${green}Backing up the PostgreSQL database (pg_dump)...${plain}"
        if ! PGDATABASE="${XUI_DB_DSN}" pg_dump --format=custom --no-owner --no-privileges -f "${update_backup_dir}/x-ui.pg.dump"; then
            echo -e "${red}pg_dump failed; refusing to update without a database rollback point.${plain}"
            return 1
        fi
        chmod 600 "${update_backup_dir}/x-ui.pg.dump" || return 1
        update_backup_db="${update_backup_dir}/x-ui.pg.dump"
    elif [[ -f "${db_file}" ]]; then
        cp -a "${db_file}" "${update_backup_dir}/x-ui.db.bak" || return 1
        chmod 600 "${update_backup_dir}/x-ui.db.bak" || return 1
        update_backup_db="${update_backup_dir}/x-ui.db.bak"
        for suffix in -wal -shm; do
            if [[ -f "${db_file}${suffix}" ]]; then
                cp -a "${db_file}${suffix}" "${update_backup_dir}/x-ui.db.bak${suffix}" || return 1
                chmod 600 "${update_backup_dir}/x-ui.db.bak${suffix}" || return 1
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
        echo "  rm -rf ${xui_folder} && cp -a ${update_backup_dir}/old-folder ${xui_folder}"
        if [[ "${update_backup_db}" == *.pg.dump ]]; then
            echo "  PGDATABASE='<your XUI_DB_DSN>' pg_restore --clean --if-exists --single-transaction ${update_backup_db}"
        elif [[ -n "${update_backup_db}" ]]; then
            echo "  cp -a ${update_backup_db} ${db_file}"
        fi
        if [[ -f "${update_backup_dir}/x-ui.sh.bak" ]]; then
            echo "  cp -a ${update_backup_dir}/x-ui.sh.bak ${xui_bin_path} && chmod +x ${xui_bin_path}"
        fi
        if [[ $release == "alpine" ]]; then
            echo "  rc-service x-ui start"
        else
            echo "  systemctl start x-ui"
        fi
    } > "${update_backup_dir}/rollback.txt" || return 1
    chmod 600 "${update_backup_dir}/rollback.txt" || return 1
    prune_update_backups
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
    echo "  rm -rf ${xui_folder} && cp -a ${update_backup_dir}/old-folder ${xui_folder}"
    if [[ "${update_backup_db}" == *.pg.dump ]]; then
        echo "  PGDATABASE='<your XUI_DB_DSN>' pg_restore --clean --if-exists --single-transaction ${update_backup_db}"
    elif [[ -n "${update_backup_db}" ]]; then
        echo "  cp -a ${update_backup_db} $(_db_file_path)"
    fi
    if [[ -f "${update_backup_dir}/x-ui.sh.bak" ]]; then
        echo "  cp -a ${update_backup_dir}/x-ui.sh.bak ${xui_bin_path} && chmod +x ${xui_bin_path}"
    fi
    if [[ $release == "alpine" ]]; then
        echo "  rc-service x-ui start"
    else
        echo "  systemctl start x-ui"
    fi
}

# _restore_copy <src> <dst>: cp -a, falling back to a copy without
# ownership preservation when
# preserving ownership is refused (setgid parent, dropped capabilities,
# NFS root-squash): the content was copied either way, and a rollback
# must not report failure — or worse, be abandoned — over ownership.
_restore_copy() {
    if cp -a "$1" "$2" 2> /dev/null; then
        return 0
    fi
    if [[ -d "$1" ]]; then
        rm -rf "$2" || return 1
    fi
    # GNU cp can preserve everything except ownership; busybox cp
    # (Alpine) cannot, so plain recursive copy is the last resort.
    cp -r --preserve=mode,timestamps,links "$1" "$2" 2> /dev/null || cp -r "$1" "$2"
}

# restore_from_backup puts back EVERYTHING the update replaced: the whole
# main folder (binary, xray/mtg sidecars, geo data, config), the menu
# script, unit + drop-ins + env file, and the database (SQLite file or
# pg_restore) once migration may have run. Returns non-zero if any piece
# could not be restored.
restore_from_backup() {
    local suffix rollback_ok=1
    if [[ $release == "alpine" ]]; then
        rc-service x-ui stop > /dev/null 2>&1
    else
        systemctl stop x-ui > /dev/null 2>&1
    fi
    if [[ -d "${update_backup_dir}/old-folder" ]]; then
        rm -rf "${xui_folder}" || rollback_ok=0
        _restore_copy "${update_backup_dir}/old-folder" "${xui_folder}" || rollback_ok=0
        chmod +x "${xui_folder}/x-ui" 2> /dev/null || rollback_ok=0
    elif [[ -f "${update_backup_dir}/x-ui.bak" ]]; then
        mkdir -p "${xui_folder}" || rollback_ok=0
        _restore_copy "${update_backup_dir}/x-ui.bak" "${xui_folder}/x-ui" && chmod +x "${xui_folder}/x-ui" || rollback_ok=0
    else
        rollback_ok=0
    fi
    if [[ -f "${update_backup_dir}/x-ui.sh.bak" ]]; then
        _restore_copy "${update_backup_dir}/x-ui.sh.bak" "${xui_bin_path}" && chmod +x "${xui_bin_path}" || rollback_ok=0
    fi
    local env_file dropin_name
    env_file="$(xui_env_file_path)"
    if [[ -f "${update_backup_dir}/x-ui.env.bak" ]]; then
        _restore_copy "${update_backup_dir}/x-ui.env.bak" "${env_file}" || rollback_ok=0
        chmod 600 "${env_file}" 2> /dev/null || true
    fi
    for dropin_name in 10-xui-sandbox.conf 15-xui-main-folder.conf; do
        if [[ -f "${update_backup_dir}/${dropin_name}.bak" ]]; then
            mkdir -p "${xui_service}/x-ui.service.d" || rollback_ok=0
            _restore_copy "${update_backup_dir}/${dropin_name}.bak" "${xui_service}/x-ui.service.d/${dropin_name}" || rollback_ok=0
        fi
    done
    if [[ -n "${update_backup_db}" ]]; then
        case "${update_stage}" in
            migrated | started | configured)
                if [[ "${update_backup_db}" == *.pg.dump ]]; then
                    if command -v pg_restore > /dev/null 2>&1 && [[ -n "${XUI_DB_DSN:-}" ]]; then
                        PGDATABASE="${XUI_DB_DSN}" pg_restore --clean --if-exists --no-owner --no-privileges --single-transaction "${update_backup_db}" > /dev/null 2>&1 || rollback_ok=0
                    else
                        rollback_ok=0
                    fi
                else
                    _restore_copy "${update_backup_db}" "$(_db_file_path)" || rollback_ok=0
                    for suffix in -wal -shm; do
                        if [[ -f "${update_backup_db}${suffix}" ]]; then
                            _restore_copy "${update_backup_db}${suffix}" "$(_db_file_path)${suffix}" || rollback_ok=0
                        else
                            rm -f "$(_db_file_path)${suffix}"
                        fi
                    done
                fi
                ;;
        esac
    fi
    if [[ $release == "alpine" ]]; then
        if [[ -f "${update_backup_dir}/x-ui.rc.bak" ]]; then
            _restore_copy "${update_backup_dir}/x-ui.rc.bak" "${xui_initd_path}" && chmod +x "${xui_initd_path}" || rollback_ok=0
            rc-update add x-ui > /dev/null 2>&1
        fi
        rc-service x-ui start > /dev/null 2>&1
    else
        if [[ -f "${update_backup_dir}/x-ui.service.bak" ]]; then
            _restore_copy "${update_backup_dir}/x-ui.service.bak" "${xui_service}/x-ui.service" || rollback_ok=0
            systemctl daemon-reload > /dev/null 2>&1
            systemctl enable x-ui > /dev/null 2>&1
        fi
        systemctl start x-ui > /dev/null 2>&1
    fi
    local attempt
    for attempt in 1 2 3 4 5; do
        service_is_active && break
        sleep 2
    done
    # Rollback health check, same probes as post-update: a live
    # process that does not serve HTTP, cannot read its DB, or has
    # a dead core is NOT a successful rollback.
    if [[ "${rollback_ok}" -eq 1 ]]; then
        local healthy=0
        for attempt in 1 2 3 4 5 6 7 8 9 10; do
            if service_is_active && panel_http_probe && panel_db_probe && panel_core_probe; then
                healthy=1
                break
            fi
            sleep 2
        done
        if [[ "${healthy}" -ne 1 ]]; then
            echo -e "${red}Rollback health check failed: previous version is not serving (service/HTTP/DB/core probe).${plain}" >&2
            rollback_ok=0
        else
            echo -e "${green}Rollback health check passed: previous version serving, HTTP/DB/core probes OK${plain}"
        fi
    fi
    [[ "${rollback_ok}" -eq 1 ]] && service_is_active
}

# Failure after the service was stopped: restore everything, restart,
# print manual commands, exit 1.
fail_with_rollback() {
    local msg="$1"
    echo -e "${red}ERROR: ${msg}${plain}"
    if [[ -z "${update_backup_dir}" || ! -d "${update_backup_dir}" ]]; then
        echo -e "${red}No backup available to roll back to; the panel may not start until this is fixed.${plain}"
        clear_update_journal
        exit 1
    fi
    echo -e "${yellow}Rolling back to the previous version (${current_xui_version:-unknown})...${plain}"
    if restore_from_backup; then
        echo -e "${green}Rollback complete; the previous version is running again.${plain}"
    else
        echo -e "${red}Automatic rollback did not fully succeed; use the manual commands below.${plain}"
    fi
    print_rollback_instructions
    clear_update_journal
    exit 1
}

# recover_interrupted_update runs at the start of an update: a journal
# left by a power loss / kill -9 mid-swap means the folder state is
# unknown, so roll back to the journal's backup before doing anything
# else. A completed update clears its journal, so a journal here is
# always an interrupted one.
recover_interrupted_update() {
    local journal stage backup_dir
    journal="$(update_journal_file)"
    [[ -f "${journal}" ]] || return 0
    stage="$(journal_value stage)"
    backup_dir="$(journal_value backup_dir)"
    if [[ -z "${backup_dir}" || ! -d "${backup_dir}" || "${stage}" == "done" || "${stage}" == "download" ]]; then
        clear_update_journal
        return 0
    fi
    # Only ever roll back from a backup under the DB folder's
    # backup/ directory: a journal pointing elsewhere (corrupt or
    # planted) must not make restore rm -rf the install and copy
    # an arbitrary tree into place.
    case "${backup_dir}" in
        "${XUI_DB_FOLDER:-/etc/x-ui}/backup/update-"*) ;;
        *)
            echo -e "${red}Update journal names an unexpected backup dir ${backup_dir}; refusing automatic rollback. Inspect it manually.${plain}" >&2
            exit 1
            ;;
    esac
    echo -e "${yellow}A previous update was interrupted (stage: ${stage:-unknown}); rolling back to ${backup_dir} before continuing...${plain}"
    update_backup_dir="${backup_dir}"
    update_stage="${stage}"
    if [[ -f "${backup_dir}/x-ui.pg.dump" ]]; then
        update_backup_db="${backup_dir}/x-ui.pg.dump"
    elif [[ -f "${backup_dir}/x-ui.db.bak" ]]; then
        update_backup_db="${backup_dir}/x-ui.db.bak"
    fi
    if restore_from_backup; then
        echo -e "${green}Interrupted update rolled back; the previous version is running again.${plain}"
        clear_update_journal
        update_backup_dir=""
        update_backup_db=""
        update_stage="download"
        return 0
    fi
    echo -e "${red}Could not roll back the interrupted update automatically.${plain}"
    print_rollback_instructions
    exit 1
}

# probe_staged_cores <staging_xui_dir>: the staged Xray binary must
# execute BEFORE the old panel is stopped/swapped. A broken core in
# the archive previously surfaced only in the post-update health
# check, after the swap + migration, forcing a full rollback.
probe_staged_cores() {
    local staged="$1" candidate xray_bin=""
    for candidate in "${staged}"/bin/xray-linux-* "${staged}"/bin/xray; do
        [[ -f "${candidate}" ]] && chmod +x "${candidate}" 2> /dev/null
        if [[ -x "${candidate}" ]]; then
            xray_bin="${candidate}"
            break
        fi
    done
    if [[ -z "${xray_bin}" ]]; then
        echo -e "${red}ERROR: Staged archive has no executable Xray core in ${staged}/bin; the current installation is untouched.${plain}" >&2
        return 1
    fi
    if ! "${xray_bin}" version > /dev/null 2>&1; then
        echo -e "${red}ERROR: Staged Xray core ${xray_bin} does not run on this machine; the current installation is untouched.${plain}" >&2
        return 1
    fi
    # When a live config exists, the staged core must accept it.
    local config_file="${xui_folder}/bin/config.json"
    if [[ -s "${config_file}" ]]; then
        if ! "${xray_bin}" run -test -c "${config_file}" > /dev/null 2>&1; then
            echo -e "${red}ERROR: Staged Xray core rejects the current config ${config_file}; the current installation is untouched.${plain}" >&2
            return 1
        fi
    fi
    return 0
}

# panel_http_probe: the panel must actually answer HTTP(S) on its
# configured port/path, not merely have a live process. Any HTTP status
# proves the listener; 000 (curl failure) does not.
panel_http_probe() {
    local settings port webpath cert scheme code
    settings="$("${xui_folder}/x-ui" setting -show true 2> /dev/null)" || return 1
    port=$(printf '%s\n' "${settings}" | awk '/^port: / {print $2}')
    webpath=$(printf '%s\n' "${settings}" | awk '/^webBasePath:/ {sub(/^webBasePath: ?/, ""); print}')
    [[ "${port}" =~ ^[0-9]+$ ]] || return 1
    cert=$("${xui_folder}/x-ui" setting -getCert true 2> /dev/null | grep 'cert:' | awk -F': ' '{print $2}' | tr -d '[:space:]')
    scheme="http"
    [[ -n "${cert}" ]] && scheme="https"
    code=$(curl -sk -o /dev/null -w '%{http_code}' --connect-timeout 3 --max-time 5 "${scheme}://127.0.0.1:${port}${webpath:-/}" 2> /dev/null)
    [[ -n "${code}" && "${code}" != "000" ]]
}

# Database probe: the DB file must exist, be non-empty, and answer a
# read query (sqlite3 quick_check when available; the panel binary's
# own settings read as fallback). Postgres installs rely on the HTTP
# probe (panel cannot serve without its DB) plus pg_isready if present.
panel_db_probe() {
    if [[ "${XUI_DB_TYPE:-}" == "postgres" || "${XUI_DB_TYPE:-}" == "postgresql" || "${XUI_DB_TYPE:-}" == "pg" ]]; then
        if command -v pg_isready > /dev/null 2>&1 && [[ -n "${XUI_DB_DSN:-}" ]]; then
            pg_isready -d "${XUI_DB_DSN}" -t 3 > /dev/null 2>&1
            return $?
        fi
        return 0
    fi
    local db_file="${XUI_DB_FOLDER:-/etc/x-ui}/x-ui.db"
    [[ -s "${db_file}" ]] || return 1
    if command -v sqlite3 > /dev/null 2>&1; then
        local result
        result=$(sqlite3 -readonly -cmd '.timeout 3000' "${db_file}" 'PRAGMA quick_check(1);' 2> /dev/null)
        [[ "${result}" == "ok" ]]
        return $?
    fi
    "${xui_folder}/x-ui" setting -show true > /dev/null 2>&1
}

# Core probe: the bundled Xray binary must execute, and when a live
# config with inbounds exists the core process must be running (a
# panel that serves HTTP while its core crash-loops is not healthy).
panel_core_probe() {
    local xray_bin=""
    for candidate in "${xui_folder}"/bin/xray-linux-* "${xui_folder}"/bin/xray; do
        if [[ -x "${candidate}" ]]; then
            xray_bin="${candidate}"
            break
        fi
    done
    [[ -n "${xray_bin}" ]] || return 1
    "${xray_bin}" version > /dev/null 2>&1 || return 1
    local config_file="${xui_folder}/bin/config.json"
    if [[ -s "${config_file}" ]] && grep -Eq '"inbounds"[[:space:]]*:[[:space:]]*\[[[:space:]]*\{' "${config_file}" 2> /dev/null; then
        pgrep -f "$(basename "${xray_bin}")" > /dev/null 2>&1 || return 1
    fi
    return 0
}

# Post-update health check: service active across consecutive checks, the
# binary reports the target version, AND the panel answers HTTP on its
# own port/path (a process that is up but not serving is not healthy).
health_check_after_update() {
    local expected_version="" actual_version="" attempt
    expected_version="${tag_version#v}"
    expected_version="${expected_version%%-*}"
    local active_streak=0
    for attempt in $(seq 1 30); do
        actual_version=$("${xui_folder}/x-ui" -v 2> /dev/null | tr -d '[:space:]')
        if [[ -n "${expected_version}" && -n "${actual_version}" && "${actual_version}" != "${expected_version}" ]]; then
            echo -e "${red}Health check failed: expected panel version ${expected_version}, binary reports ${actual_version}${plain}"
            return 1
        fi
        if service_is_active && [[ -n "${actual_version}" ]] && panel_http_probe && panel_db_probe && panel_core_probe; then
            active_streak=$((active_streak + 1))
            if [[ "${active_streak}" -ge 3 ]]; then
                echo -e "${green}Health check passed: service stayed active, panel version ${actual_version}, HTTP/DB/core probes OK${plain}"
                return 0
            fi
        else
            active_streak=0
        fi
        sleep 2
    done
    echo -e "${red}Health check failed: x-ui service is not active/serving after the update (binary version: ${actual_version:-unknown})${plain}"
    return 1
}

# --- Release signature verification (item 85) -------------------------
# The .sha256 sidecar is same-source: whoever can replace an asset can
# replace its sidecar. Signed releases additionally publish
# checksums.txt (a manifest over all 22 base assets, header-bound to
# the release tag) plus exactly one signature asset:
# checksums.txt.cosign.bundle (cosign key or CI keyless) or
# checksums.txt.minisig (minisign). This verifies, in order: manifest
# header == requested tag, manifest lists 22 assets, the downloaded
# asset's hash matches the manifest, and the signature over the
# manifest verifies against the configured trust anchor:
#   cosign keyless (default): certificate identity
#     https://github.com/<owner>/<XR_SOURCE_REPO_NAME:-CX-3XUI>/.github/workflows/release.yml@refs/tags/<tag>
#     issuer https://token.actions.githubusercontent.com
#     (override: XR_COSIGN_CERTIFICATE_IDENTITY[_REGEXP],
#      XR_COSIGN_OIDC_ISSUER, XR_SOURCE_REPO_NAME)
#   cosign key: XR_COSIGN_PUBLIC_KEY_FILE=<public key file>
#   minisign:   XR_MINISIGN_PUBLIC_KEY=<base64 public key>
# Outcomes are never blurred:
#   * no manifest/signature assets: UNSIGNED release — degradation
#     is explicit, never silent (C4): an interactive operator must
#     type "yes" to proceed, XR_ALLOW_UNSIGNED_RELEASE=1/true/yes is
#     the recorded pre-acknowledgement (panel UI confirmation /
#     automation), and non-interactive runs (cloud-init, panel-
#     launched update) proceed only with a loud warning plus a
#     record appended to ${XR_UNSIGNED_RELEASE_LOG:-/etc/x-ui/unsigned-releases.log}.
#     Unsigned releases stay installable (operator-chosen unsigned
#     asset set); they are never presented as verified.
#   * signature present but cosign/minisign or its trust anchor is
#     unavailable: REFUSE — a signed release must never silently
#     degrade to the same-source checksum on a server that merely
#     lacks the verifier;
#   * XR_REQUIRE_RELEASE_SIGNATURE (1/true/yes) additionally refuses
#     the explicitly UNSIGNED case above;
#   * manifest/signature inconsistent, hash mismatch, or a signature
#     that fails verification: always refuse (return 1).
# verify_release_signature <release-base-url> <tag> <asset> <local-file>
verify_release_signature() {
    local base="$1" tag="$2" asset="$3" file="$4"
    local tmp code name header expected actual lines identity issuer trusted
    local not_verified_reason=""
    tmp=$(mktemp -d) || return 1
    for name in checksums.txt checksums.txt.cosign.bundle checksums.txt.minisig; do
        code=$(${curl_bin:-curl} -sL --retry 3 --retry-delay 3 --connect-timeout 15 --max-time 120 -o "$tmp/$name" -w '%{http_code}' "$base/$name" 2> /dev/null)
        if [[ "$code" == "404" ]]; then
            rm -f "$tmp/$name"
        elif [[ "$code" != "200" || ! -s "$tmp/$name" ]]; then
            echo -e "${red}Failed to download $name for $tag (HTTP ${code:-none}); cannot tell whether this release is signed, refusing.${plain}" >&2
            rm -rf "$tmp"
            return 1
        fi
    done
    if [[ ! -f "$tmp/checksums.txt" && ! -f "$tmp/checksums.txt.cosign.bundle" && ! -f "$tmp/checksums.txt.minisig" ]]; then
        rm -rf "$tmp"
        if [[ "${XR_REQUIRE_RELEASE_SIGNATURE:-}" =~ ^([1]|[Tt][Rr][Uu][Ee]|[Yy][Ee][Ss])$ ]]; then
            echo -e "${red}Release $tag is UNSIGNED (no checksums.txt/signature asset) and XR_REQUIRE_RELEASE_SIGNATURE=1; refusing.${plain}" >&2
            return 1
        fi
        # C4: unsigned degradation must be explicit and recorded,
        # not a warning line nobody sees. Interactive operators
        # confirm by typing yes; XR_ALLOW_UNSIGNED_RELEASE is the
        # explicit pre-acknowledgement; non-interactive automation
        # (cloud-init, panel-launched update.sh) is not broken, but
        # every path warns loudly and appends a record.
        local ack_mode="" ack_answer="" ack_log=""
        if [[ "${XR_ALLOW_UNSIGNED_RELEASE:-}" =~ ^([1]|[Tt][Rr][Uu][Ee]|[Yy][Ee][Ss])$ ]]; then
            ack_mode="env"
        elif [[ -t 0 && "${XUI_NONINTERACTIVE:-0}" != "1" ]]; then
            echo -e "${yellow}WARNING: release $tag is UNSIGNED (no checksums.txt/signature asset). Only the same-source .sha256 checksum can be checked; this is not signature verification.${plain}" >&2
            printf 'Type yes to proceed with the UNSIGNED release %s: ' "$tag" >&2
            read -r ack_answer || ack_answer=""
            if [[ ! "$ack_answer" =~ ^[Yy][Ee][Ss]$ ]]; then
                echo -e "${red}Unsigned release $tag was not confirmed; refusing. Re-run and type yes, or set XR_ALLOW_UNSIGNED_RELEASE=1 to acknowledge explicitly.${plain}" >&2
                return 1
            fi
            ack_mode="interactive"
        else
            ack_mode="noninteractive"
        fi
        echo -e "${yellow}WARNING: release $tag is UNSIGNED (no checksums.txt/signature asset); proceeding on the same-source .sha256 checksum only (acknowledged: $ack_mode). This is not signature verification.${plain}" >&2
        ack_log="${XR_UNSIGNED_RELEASE_LOG:-/etc/x-ui/unsigned-releases.log}"
        if ! { mkdir -p "$(dirname "$ack_log")" && printf '%s tag=%s asset=%s ack=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$tag" "$asset" "$ack_mode" >> "$ack_log"; } 2> /dev/null; then
            echo -e "${yellow}WARNING: could not record the unsigned-release acknowledgement in $ack_log.${plain}" >&2
        fi
        # Child scripts for the same release (x-ui.sh -> install.sh/
        # update.sh) must not prompt a second time; they still warn
        # and record with ack=env.
        export XR_ALLOW_UNSIGNED_RELEASE=1
        return 0
    fi
    if [[ ! -f "$tmp/checksums.txt" ]] \
        || { [[ -f "$tmp/checksums.txt.cosign.bundle" ]] && [[ -f "$tmp/checksums.txt.minisig" ]]; } \
        || { [[ ! -f "$tmp/checksums.txt.cosign.bundle" ]] && [[ ! -f "$tmp/checksums.txt.minisig" ]]; }; then
        echo -e "${red}Release $tag has an inconsistent signature asset set (want checksums.txt plus exactly one of checksums.txt.cosign.bundle / checksums.txt.minisig); refusing.${plain}" >&2
        rm -rf "$tmp"
        return 1
    fi
    header=$(head -n 1 "$tmp/checksums.txt")
    lines=$(grep -vc '^#' "$tmp/checksums.txt")
    expected=$(awk -v a="$asset" '$2 == a {print $1}' "$tmp/checksums.txt")
    actual=$(sha256sum "$file" 2> /dev/null | awk '{print $1}')
    if [[ "$header" != "# xrpanel-release $tag" || "$lines" != "22" \
        || ! "$expected" =~ ^[0-9a-f]{64}$ || "$expected" != "$actual" ]]; then
        echo -e "${red}Signed manifest checksums.txt does not match $asset for $tag (header/asset-count/hash); refusing.${plain}" >&2
        rm -rf "$tmp"
        return 1
    fi
    if [[ -f "$tmp/checksums.txt.cosign.bundle" ]]; then
        if ! command -v cosign > /dev/null 2>&1; then
            not_verified_reason="cosign is not installed"
        elif [[ -n "${XR_COSIGN_PUBLIC_KEY_FILE:-}" ]]; then
            if cosign verify-blob --key "$XR_COSIGN_PUBLIC_KEY_FILE" --bundle "$tmp/checksums.txt.cosign.bundle" "$tmp/checksums.txt" > /dev/null 2>&1; then
                echo -e "${green}Release signature verified (cosign key): checksums.txt covers $asset ($tag).${plain}"
                rm -rf "$tmp"
                return 0
            fi
            echo -e "${red}Release signature verification FAILED (cosign key) for $tag; refusing.${plain}" >&2
            rm -rf "$tmp"
            return 1
        else
            identity="${XR_COSIGN_CERTIFICATE_IDENTITY:-https://github.com/${XUI_REPO_OWNER}/${XR_SOURCE_REPO_NAME:-CX-3XUI}/.github/workflows/release.yml@refs/tags/${tag}}"
            issuer="${XR_COSIGN_OIDC_ISSUER:-https://token.actions.githubusercontent.com}"
            if [[ -n "${XR_COSIGN_CERTIFICATE_IDENTITY_REGEXP:-}" ]]; then
                if cosign verify-blob --bundle "$tmp/checksums.txt.cosign.bundle" --certificate-identity-regexp "$XR_COSIGN_CERTIFICATE_IDENTITY_REGEXP" --certificate-oidc-issuer "$issuer" "$tmp/checksums.txt" > /dev/null 2>&1; then
                    echo -e "${green}Release signature verified (cosign keyless): checksums.txt covers $asset ($tag).${plain}"
                    rm -rf "$tmp"
                    return 0
                fi
            elif cosign verify-blob --bundle "$tmp/checksums.txt.cosign.bundle" --certificate-identity "$identity" --certificate-oidc-issuer "$issuer" "$tmp/checksums.txt" > /dev/null 2>&1; then
                echo -e "${green}Release signature verified (cosign keyless, $identity): checksums.txt covers $asset ($tag).${plain}"
                rm -rf "$tmp"
                return 0
            fi
            echo -e "${red}Release signature verification FAILED (cosign keyless, expected identity $identity) for $tag; refusing. If this release was signed with a local cosign key, set XR_COSIGN_PUBLIC_KEY_FILE to its public key.${plain}" >&2
            rm -rf "$tmp"
            return 1
        fi
    else
        if ! command -v minisign > /dev/null 2>&1; then
            not_verified_reason="minisign is not installed"
        elif [[ -z "${XR_MINISIGN_PUBLIC_KEY:-}" ]]; then
            not_verified_reason="XR_MINISIGN_PUBLIC_KEY is not set"
        else
            trusted=$(minisign -V -Q -m "$tmp/checksums.txt" -x "$tmp/checksums.txt.minisig" -P "$XR_MINISIGN_PUBLIC_KEY" 2> /dev/null)
            if [[ $? -ne 0 || "$trusted" != *"$tag"* ]]; then
                echo -e "${red}Release signature verification FAILED (minisign) for $tag; refusing.${plain}" >&2
                rm -rf "$tmp"
                return 1
            fi
            echo -e "${green}Release signature verified (minisign): checksums.txt covers $asset ($tag).${plain}"
            rm -rf "$tmp"
            return 0
        fi
    fi
    rm -rf "$tmp"
    echo -e "${red}Release $tag carries a signature asset but it cannot be verified here ($not_verified_reason); refusing rather than degrading to the same-source .sha256 checksum. Install cosign/minisign or set the trust anchor (XR_COSIGN_PUBLIC_KEY_FILE / XR_MINISIGN_PUBLIC_KEY), then retry.${plain}" >&2
    return 1
}

update_x-ui() {
    # Optional version argument: `update.sh v3.15.0-xrpanel` (or
    # 3.15.0). Previously the argument was accepted and
    # silently ignored, updating to latest instead of the asked version.
    local requested_tag="${1:-}"
    local parent_dir
    parent_dir="$(dirname "${xui_folder}")"
    mkdir -p "${parent_dir}" || _fail "ERROR: Cannot create ${parent_dir}"
    cd "${parent_dir}" || _fail "ERROR: Cannot enter ${parent_dir}/"
    command -v sha256sum > /dev/null 2>&1 || _fail "ERROR: Command 'sha256sum' not found; cannot verify the release checksum."
    command -v tar > /dev/null 2>&1 || _fail "ERROR: Command 'tar' not found."

    load_xui_env
    recover_interrupted_update

    if [ -f "${xui_folder}/x-ui" ]; then
        current_xui_version=$(${xui_folder}/x-ui -v 2> /dev/null | tr -d '[:space:]')
        if [[ -z "${current_xui_version}" ]]; then
            _fail "ERROR: Current x-ui binary does not report a version; refusing to update. The current installation is untouched."
        fi
        echo -e "${green}Current x-ui version: ${current_xui_version}${plain}"
    else
        _fail "ERROR: Current x-ui version: unknown (no binary at ${xui_folder}/x-ui)"
    fi

    check_disk_space "${parent_dir}" 1048576 || _fail "ERROR: Insufficient disk space for the update."
    echo -e "${green}Downloading new x-ui version...${plain}"

    # Target resolution: explicit argument wins, then XUI_UPDATE_TAG
    # (the panel), then latest stable.
    if [[ -n "${requested_tag}" ]]; then
        tag_version="${requested_tag}"
        if [[ "${tag_version}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
            tag_version="v${tag_version}-xrpanel"
        elif [[ ! "${tag_version}" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-xrpanel)?$ ]]; then
            _fail "ERROR: Invalid version argument '${requested_tag}'; use e.g. v3.15.0-xrpanel or 3.15.0."
        fi
        echo -e "${green}Using requested update tag: ${tag_version}${plain}"
    elif [[ -n "${XUI_UPDATE_TAG}" ]]; then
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
            tag_version=$(${curl_bin} -Ls --retry 5 --retry-delay 3 --connect-timeout 15 --max-time 60 "https://api.github.com/repos/${XUI_REPO_OWNER}/${XUI_REPO_NAME}/releases/latest" 2> /dev/null | grep '"tag_name":' | sed -E 's/.*"([^"]+)".*/\1/')
        fi
        if [[ ! -n "$tag_version" ]]; then
            _fail "ERROR: Failed to fetch x-ui version, it may be due to GitHub API restrictions, please try it later"
        fi
    fi
    # Rollback floor, same as the panel picker and install.sh: at or
    # below v3.11.23 a release has no verified update.sh/.sha256 asset
    # set and predates the database schema guard, so never install it
    # from here either — whichever source named the tag (argument,
    # XUI_UPDATE_TAG, or the latest-release lookup).
    if true; then
        if [[ ! "$tag_version" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-xrpanel)?$ ]]; then
            _fail "ERROR: Invalid target version '${tag_version}'; use e.g. v3.15.0-xrpanel or 3.15.0."
        fi
        _tag_numeric="${tag_version#v}"
        _tag_numeric="${_tag_numeric%-xrpanel}"
        _min_version="3.11.24"
        if [[ "$(printf '%s\n' "$_min_version" "$_tag_numeric" | sort -V | head -n1)" != "$_min_version" ]]; then
            _fail "ERROR: Version ${tag_version} is below the minimum installable version v${_min_version}-xrpanel (older releases have no verified update.sh asset); refusing to install or roll back to it. The current installation is untouched."
        fi
    fi
    echo -e "Got x-ui target version: ${tag_version}, beginning the installation..."
    # x-ui.rc and the unit files must come from the binary's own
    # release. x-ui.sh ships in the archive and needs no GitHub check.
    script_ref="${tag_version}"
    [[ $release == "alpine" ]] && require_repo_files "${script_ref}" "x-ui.rc"
    local arch_name
    arch_name="$(arch)" || _fail "ERROR: Unsupported CPU architecture: $(uname -m)"
    archive="${xui_folder}-linux-${arch_name}.tar.gz"
    wait_for_release_asset "https://github.com/${XUI_REPO_OWNER}/${XUI_REPO_NAME}/releases/download/${tag_version}/x-ui-linux-${arch_name}.tar.gz"
    # Bounded, retried download: no timeout/retry meant a stalled
    # connection hung the update (and its lock) forever.
    if ! ${curl_bin} -fLR --retry 5 --retry-all-errors --retry-delay 3 --connect-timeout 15 --speed-limit 1024 --speed-time 120 --max-time 1800 -o "${archive}" "https://github.com/${XUI_REPO_OWNER}/${XUI_REPO_NAME}/releases/download/${tag_version}/x-ui-linux-${arch_name}.tar.gz" 2> /dev/null; then
        rm -f "${archive}"
        _fail "ERROR: Failed to download x-ui, please be sure that your server can access GitHub"
    fi
    if [[ ! -s "${archive}" ]]; then
        rm -f "${archive}"
        _fail "ERROR: Downloaded x-ui release archive is empty, please be sure that your server can access GitHub"
    fi
    # Releases publish <asset>.sha256 next to each archive. A mismatch, a
    # failed sidecar download or a missing sidecar (404) all abort the
    # update: an unverified archive is never installed.
    rm -f "${archive}.sha256"
    sidecar_code=$(${curl_bin} -sL --retry 5 --retry-all-errors --retry-delay 3 --connect-timeout 15 --max-time 120 -o "${archive}.sha256" -w '%{http_code}' "https://github.com/${XUI_REPO_OWNER}/${XUI_REPO_NAME}/releases/download/${tag_version}/x-ui-linux-${arch_name}.tar.gz.sha256" 2> /dev/null)
    if [[ "${sidecar_code}" == "200" ]]; then
        expected_sha256=$(awk 'NR == 1 {print $1}' "${archive}.sha256")
        actual_sha256=$(sha256sum "${archive}" | awk '{print $1}')
        rm -f "${archive}.sha256"
        if [[ ! "${expected_sha256}" =~ ^[0-9a-f]{64}$ || "${expected_sha256}" != "${actual_sha256}" ]]; then
            rm -f "${archive}"
            _fail "ERROR: Checksum mismatch for $(basename "${archive}"): expected ${expected_sha256:-<none>}, got ${actual_sha256}"
        fi
        echo -e "${green}Checksum verified: ${actual_sha256}${plain}"
        # Signature layer (item 85). The manifest header always
        # carries the full -xrpanel tag even when the requested
        # version was given bare.
        local sig_tag="${tag_version}"
        [[ "${sig_tag}" == *-xrpanel ]] || sig_tag="${sig_tag}-xrpanel"
        if ! verify_release_signature "https://github.com/${XUI_REPO_OWNER}/${XUI_REPO_NAME}/releases/download/${tag_version}" "${sig_tag}" "x-ui-linux-${arch_name}.tar.gz" "${archive}"; then
            rm -f "${archive}"
            _fail "ERROR: Release signature check refused x-ui-linux-${arch_name}.tar.gz (${sig_tag}); the current installation is untouched."
        fi
    elif [[ "${sidecar_code}" == "404" ]]; then
        rm -f "${archive}.sha256" "${archive}"
        _fail "ERROR: No checksum published for ${tag_version} (HTTP 404); refusing to install an unverified archive. The current installation is untouched."
    else
        rm -f "${archive}.sha256" "${archive}"
        _fail "ERROR: Failed to download the checksum for x-ui-linux-${arch_name}.tar.gz (HTTP ${sidecar_code})"
    fi

    local archive_kb
    archive_kb=$(du -k "${archive}" 2> /dev/null | awk '{print $1}')
    if [[ "${archive_kb}" =~ ^[0-9]+$ ]]; then
        db_kb=$(du -sk "${XUI_DB_FOLDER:-/etc/x-ui}" 2> /dev/null | awk '{print $1}')
        [[ "${db_kb}" =~ ^[0-9]+$ ]] || db_kb=0
        check_disk_space "${parent_dir}" $((archive_kb * 4 + db_kb + 262144)) || { rm -f "${archive}"; _fail "ERROR: Insufficient disk space to extract the update and keep a rollback backup."; }
    fi

    # Extract and validate in a staging directory FIRST, while the old
    # panel keeps running. The old code extracted in place over the live
    # folder after deleting pieces of it: an interrupted extraction left
    # a folder that was neither version.
    local staging_dir
    staging_dir=$(mktemp -d "${parent_dir}/.x-ui-staging.XXXXXX") || { rm -f "${archive}"; _fail "ERROR: Could not create the staging directory in ${parent_dir}."; }
    if ! tar -xzf "${archive}" -C "${staging_dir}" > /dev/null 2>&1; then
        rm -rf "${staging_dir}" "${archive}"
        _fail "ERROR: Failed to extract the x-ui release archive; the current installation is untouched."
    fi
    rm -f "${archive}"
    if [[ ! -s "${staging_dir}/x-ui/x-ui" || ! -s "${staging_dir}/x-ui/x-ui.sh" ]] || ! bash -n "${staging_dir}/x-ui/x-ui.sh"; then
        rm -rf "${staging_dir}"
        _fail "ERROR: Extracted archive is missing a valid x-ui binary or x-ui.sh; the current installation is untouched."
    fi
    chmod +x "${staging_dir}/x-ui/x-ui" "${staging_dir}/x-ui/x-ui.sh" || { rm -rf "${staging_dir}"; _fail "ERROR: Could not make the staged binary executable."; }
    if ! "${staging_dir}/x-ui/x-ui" -v > /dev/null 2>&1; then
        rm -rf "${staging_dir}"
        _fail "ERROR: Staged x-ui binary does not run on this machine; the current installation is untouched."
    fi
    if ! probe_staged_cores "${staging_dir}/x-ui"; then
        rm -rf "${staging_dir}"
        _fail "ERROR: Staged core probe failed; the current installation is untouched."
    fi
    # ARM naming: the panel maps GOARCH=arm to "arm32" for Xray; mtg keeps "arm".
    if [[ "${arch_name}" == "armv5" || "${arch_name}" == "armv6" || "${arch_name}" == "armv7" ]]; then
        mv "${staging_dir}/x-ui/bin/xray-linux-${arch_name}" "${staging_dir}/x-ui/bin/xray-linux-arm32" || { rm -rf "${staging_dir}"; _fail "ERROR: Failed to rename the Xray binary for ARM."; }
        chmod +x "${staging_dir}/x-ui/bin/xray-linux-arm32" || true
        if [[ -f "${staging_dir}/x-ui/bin/mtg-linux-${arch_name}" ]]; then
            mv "${staging_dir}/x-ui/bin/mtg-linux-${arch_name}" "${staging_dir}/x-ui/bin/mtg-linux-arm" || { rm -rf "${staging_dir}"; _fail "ERROR: Failed to rename the mtg binary for ARM."; }
            chmod +x "${staging_dir}/x-ui/bin/mtg-linux-arm" || true
        fi
    fi
    chmod +x "${staging_dir}/x-ui/bin/xray-linux-${arch_name}" 2> /dev/null || true
    chmod +x "${staging_dir}/x-ui/bin/mtg-linux-${arch_name}" 2> /dev/null || true
    chmod +x "${staging_dir}/x-ui/bin/mtg-linux-arm" 2> /dev/null || true

    # Download everything before x-ui stops, because its Xray and any panel egress bridge
    # stop with it. Alpine's init script is the only file the archive lacks.
    if [[ $release == "alpine" ]]; then
        echo -e "${green}Downloading startup unit x-ui.rc...${plain}"
        xui_rc_temp="${xui_initd_path}.tmp.$$"
        rm -f "${xui_rc_temp}"
        if ! ${curl_bin} -fLR --retry 5 --retry-all-errors --retry-delay 3 --connect-timeout 15 --max-time 120 -o "${xui_rc_temp}" "https://raw.githubusercontent.com/${XUI_REPO_OWNER}/${XUI_REPO_NAME}/${script_ref}/x-ui.rc" > /dev/null 2>&1; then
            rm -f "${xui_rc_temp}"
            rm -rf "${staging_dir}"
            _fail "ERROR: Failed to download startup unit x-ui.rc, please be sure that your server can access GitHub"
        fi
        if [[ ! -s "${xui_rc_temp}" ]]; then
            rm -f "${xui_rc_temp}"
            rm -rf "${staging_dir}"
            _fail "ERROR: Downloaded startup unit x-ui.rc is empty, please be sure that your server can access GitHub"
        fi
    fi

    if [[ ! -e ${xui_folder}/ ]]; then
        rm -rf "${staging_dir}"
        _fail "ERROR: x-ui not installed."
    fi
    echo -e "${green}Stopping x-ui...${plain}"
    if [[ $release == "alpine" ]]; then
        if [ ! -f "${xui_initd_path}" ]; then
            rm -rf "${staging_dir}"
            _fail "ERROR: x-ui service unit not installed."
        fi
        rc-service x-ui stop > /dev/null 2>&1
    else
        if [ ! -f "${xui_service}/x-ui.service" ]; then
            rm -rf "${staging_dir}"
            _fail "ERROR: x-ui systemd unit not installed."
        fi
        systemctl stop x-ui > /dev/null 2>&1
    fi
    if service_is_active; then
        rm -rf "${staging_dir}"
        _fail "ERROR: x-ui service is still running after stop; refusing to replace files under a live panel. The current installation is untouched."
    fi
    update_stage="stopped"
    if ! write_update_journal; then
        rm -rf "${staging_dir}"
        if [[ $release == "alpine" ]]; then rc-service x-ui start > /dev/null 2>&1; else systemctl start x-ui > /dev/null 2>&1; fi
        _fail "ERROR: Could not write the update journal; aborting with the current installation untouched and restarted."
    fi
    # Back up DB + unit/env/drop-ins before anything is replaced. On
    # failure, restart the old panel and abort -- never update without
    # a backup.
    if ! backup_before_update; then
        echo -e "${red}ERROR: Failed to back up the current installation; aborting the update.${plain}"
        if [[ $release == "alpine" ]]; then
            rc-service x-ui start > /dev/null 2>&1
        else
            systemctl start x-ui > /dev/null 2>&1
        fi
        rm -rf "${staging_dir}"
        clear_update_journal
        exit 1
    fi
    journal_or_rollback "stopped"
    # Kill leftover mtg/tuic sidecars; the new panel respawns clean ones.
    pkill -f 'mtg-linux-[^ ]* run ' > /dev/null 2>&1 || true
    pkill -f 'tuic-server.*-c .*bin/tuic/tuic_[0-9]+\.json' > /dev/null 2>&1 || true

    # Atomic-ish swap: old folder moves into the backup (kept for
    # rollback/manual recovery), staged folder moves into place. Both
    # are renames on the same filesystem; the journal records the stage
    # so a power loss between them is recovered on the next run.
    journal_or_rollback "swapping"
    if ! mv "${xui_folder}" "${update_backup_dir}/old-folder"; then
        rm -rf "${staging_dir}"
        fail_with_rollback "Could not move the current installation into the backup."
    fi
    if ! mv "${staging_dir}/x-ui" "${xui_folder}"; then
        rm -rf "${staging_dir}"
        fail_with_rollback "Could not move the new installation into place."
    fi
    rmdir "${staging_dir}" 2> /dev/null || rm -rf "${staging_dir}"
    journal_or_rollback "replaced"
    cd "${xui_folder}" || fail_with_rollback "Could not enter ${xui_folder}."

    # Restore custom bin/ files the release does not ship (hand-placed
    # geo data), never overwriting shipped files or runtime state.
    if [[ -d "${update_backup_dir}/old-folder/bin" ]]; then
        local restored_custom_bin=() f rel
        while IFS= read -r -d '' f; do
            rel="${f#"${update_backup_dir}/old-folder/bin"/}"
            case "${rel}" in
                config.json | mtproto | mtproto/* | tuic | tuic/* | tuic-server | tuic-server-*) continue ;;
            esac
            if [[ ! -e "bin/${rel}" ]]; then
                mkdir -p "bin/$(dirname "${rel}")"
                cp -a "${f}" "bin/${rel}"
                restored_custom_bin+=("${rel}")
            fi
        done < <(find "${update_backup_dir}/old-folder/bin" \( -type f -o -type l \) -print0)
        if [[ ${#restored_custom_bin[@]} -gt 0 ]]; then
            echo -e "${green}Restored custom file(s) in bin/ not shipped by this release: ${restored_custom_bin[*]}${plain}"
        fi
    fi
    rm -f bin/tuic-server bin/tuic-server-* > /dev/null 2>&1 || true
    rm -rf bin/tuic > /dev/null 2>&1 || true

    # The archive's x-ui.sh is built from the same commit as the binary.
    echo -e "${green}Installing x-ui.sh script...${plain}"
    local xui_script_temp="${xui_bin_path}-temp.$$"
    if ! cp -f "${xui_folder}/x-ui.sh" "${xui_script_temp}" || ! mv -f "${xui_script_temp}" "${xui_bin_path}"; then
        rm -f "${xui_script_temp}"
        fail_with_rollback "Failed to install x-ui.sh script."
    fi
    chmod +x "${xui_folder}/x-ui.sh" > /dev/null 2>&1 || fail_with_rollback "Failed to make x-ui.sh executable."
    chmod +x "${xui_bin_path}" > /dev/null 2>&1 || fail_with_rollback "Failed to make ${xui_bin_path} executable."
    mkdir -p /var/log/x-ui > /dev/null 2>&1 || echo -e "${yellow}Warning: could not create /var/log/x-ui.${plain}"
    chown -R root:root "${xui_folder}" > /dev/null 2>&1 || echo -e "${yellow}Warning: chown of ${xui_folder} failed.${plain}"
    if [ -f "${xui_folder}/bin/config.json" ]; then
        chmod 640 "${xui_folder}/bin/config.json" > /dev/null 2>&1
    fi

    # Finish the schema/data migrations before the service starts, so the service and
    # config_after_update's CLI calls never run them on the same database at once (#6728).
    echo -e "${green}Migrating database...${plain}"
    journal_or_rollback "migrated"
    if ! "${xui_folder}/x-ui" migrate; then
        fail_with_rollback "Database migration with the new binary failed."
    fi

    if [[ $release == "alpine" ]]; then
        echo -e "${green}Installing startup unit x-ui.rc...${plain}"
        mv -f "${xui_rc_temp}" "${xui_initd_path}"
        if [[ $? -ne 0 ]]; then
            rm -f "${xui_rc_temp}"
            fail_with_rollback "Failed to install startup unit x-ui.rc."
        fi
        chmod +x "${xui_initd_path}" > /dev/null 2>&1 || fail_with_rollback "Failed to make x-ui.rc executable."
        chown root:root "${xui_initd_path}" > /dev/null 2>&1
        rc-update add x-ui > /dev/null 2>&1 || fail_with_rollback "Failed to enable the x-ui service (rc-update add)."
        rc-service x-ui start > /dev/null 2>&1 || fail_with_rollback "Failed to start the x-ui service."
        journal_or_rollback "started"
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
        journal_or_rollback "started"
    fi

    journal_or_rollback "configured"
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

    update_stage="done"
    clear_update_journal
    prune_update_backups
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
load_xui_env
acquire_maintenance_lock
require_writable_update_paths
if ! install_base; then
    # Not silently ignored: continue only when every tool the update
    # actually needs is already present, and say so loudly.
    missing_tools=""
    for tool in curl tar sha256sum openssl flock; do
        command -v "${tool}" > /dev/null 2>&1 || missing_tools="${missing_tools} ${tool}"
    done
    if [[ -n "${missing_tools}" ]]; then
        _fail "ERROR: Dependency installation failed and required tools are missing:${missing_tools}. Fix the package manager and retry; the current installation is untouched."
    fi
    echo -e "${yellow}Warning: dependency installation reported errors, but all required tools are present; continuing.${plain}"
fi
update_x-ui "$1"
