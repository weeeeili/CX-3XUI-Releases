## v3.11.23-xrpanel 更新日志（2026-12-18）

流量显示单位修正版：监控里的流量数字改按十进制显示，与商家后台一致。

- **流量显示改十进制**：监控卡片「本月流量已用」、详情「本周期已用」和「累计流量」上下行，统一按 1 GB = 1,000,000,000 字节（十进制）显示，和商家计费、月额度、官方已用校准的口径一致。此前按 1024 进制显示，校准填的官方数值在卡片上会小约 7%（如官方 100 GB 显示成约 93 GB），百分比本身一直是对的；本版与商家后台字面一致。
- 内存、硬盘、网速等非流量显示不变，仍按 1024 进制。
- 无后端改动，校准值、额度、百分比和报警计算都不变，只是显示数字对齐。

## v3.11.22-xrpanel 更新日志（2026-12-18）

更新与安装地址迁移版：面板自动更新、一键安装命令改指公开安装包仓库 `CX-3XUI-Releases`（只放安装包、安装/更新脚本与更新日志），源码仓库将转私有。

- 面板内检查更新、版本列表、更新脚本下载地址全部改指公开安装包仓库。
- `install.sh`、`update.sh`、`x-ui.sh` 默认仓库名改为 `CX-3XUI-Releases`；资产命名与 `.sha256` 校验和 sidecar 不变。
- 安装包仍为空面板，无任何个人数据。
- 旧版本的一键安装命令在源码仓库转私有后失效，请改用新命令（见 README）。
- **流量校准（官方已用）**：每台服务器设置里可填「官方已用校准（GB）」——面板已用和商家后台对不上时，把商家显示的本周期已用填进去，保存后监控已用立刻变成该数值，之后面板继续统计新增流量；下个周期重置后校准自动失效、从 0 重新累计。清空保存即取消校准，改填新数值即重新校准。流量百分比与超额报警都按校准后的数值算，监控卡片/详情会标注「已按官方校准」。
- **流量重置日可手动指定**：重置日默认跟随到期日；商家重置日和到期日不一致时，在设置里手动填重置日即可（填了以手动为准，清空恢复跟随到期日）。存量服务器行为不变。
- **新增服务器默认 1TB 额度、双向都算**：新加的服务器月流量额度默认 1024 GB、统计方向默认双向都算（上传+下载），可在设置里改；面板本机默认仍为不限量。存量服务器的额度和方向不自动改。
- **不限量服务器蓝色流量条**：额度填 0（不限量）时，监控卡片和详情显示蓝色满格流量条并标注「不限量」，与有额度的绿色百分比条明显区别；已用数字照常显示，不限量不触发流量档位报警。

## v3.11.21-xrpanel 更新日志（2026-12-18）

隐私清理版：把代码示例、测试数据和默认值里写死的真实服务器 IP、个人域名、SSH 端口全部换成文档示例值（203.0.113.x、example.com）。

- 通配符证书默认路径改为通用 `/root/cert/wildcard.example.com/fullchain.pem` 与 `privkey.pem`。面板数据库里已保存过证书路径设置的，不受影响；没保存过的，更新后需在设置里填一次自己的真实路径，新建 TLS 入站自动填才会填对。
- 界面输入框示例、测试数据、安装/更新日志文档中的真实 IP 与域名同步清理。
- 功能与 v3.11.20 一致，无其它改动。
- 旧版本 release 与 tag 已删除，只保留本版。注意：删除 release/tag 不清除 git 提交历史，旧提交中仍可查到这些信息；彻底清除需重写仓库历史或将仓库改私有。

## v3.11.20-xrpanel 更新日志（2026-12-18）

全量审计修复批次：流量、报警、备份、更新、供应链与多处可靠性/安全修复。

### 新功能与行为变化
- **流量重置日跟随到期日**：每台服务器的每月流量重置日自动取到期日的几号（短月自动收尾，如 31 号在 2 月按月末）；改到期日不会清掉已累计流量。没填到期日的保持手动设置。
- **企业微信报警接通**：服务器监控报警可走企业微信群机器人（消息推送）/通用 Webhook，与 Telegram、Discord 并列；报警只有通道确认送达才算已发，失败自动排队重试，不再假装发出。测试通知逐通道报告结果。
- **数据库备份加密**：设置备份口令后，下载/Telegram/Discord/定时/迁移备份全部加密（Argon2id + AES-256-GCM，.enc 格式），加密失败绝不回退明文；没设口令时外发备份和设置页有醒目明文警告。恢复支持解密。
- **面板更新更安全**：更新前自动备份数据库、旧程序和服务文件（保留 5 份）；更新后健康检查（服务在跑且版本对得上），失败自动回滚并给出手动恢复命令，不再假报成功。
- **供应链校验**：构建下载的 Xray、工具链、mtg、geo 数据全部钉版本并校验 sha256（Xray 另与官方 .dgst 双重核对）；GitHub Actions 全部钉到具体提交；安装脚本不再 curl|sh、不再回退到 main 分支。

### 安全修复
- 反向代理后会话 Cookie 带 Secure（只信任本机代理的转发头，伪造头无效）。
- 远程入站配置和证书文件权限收紧为 600；gost 密码不再出现在服务文件和进程列表里。注意：出口密码不能再含空格、引号、#、反斜杠，老密码含这些字符的部署会报错，需改密码。
- 入站备注等输入防注入：备注、服务器地址、用户名做字符校验，部署脚本改安全写法。

### 可靠性修复
- 监控：核心状态不再误报 inactive；全部采集失败如实报失败；手动/定时采集不打架；自动续费真顺延并报警；数据超过 10 分钟没更新显示未知；证书文件丢失/过期报警；事件记录自动清理 90 天前。流量方向默认值统一为双向（已有服务器的出站设置不自动改）。
- 订阅改写：域名别名也走中转映射；单端口中转优先于整机；Clash/sing-box 多种写法、IPv6 地址正确处理；改写失败记日志。
- 证书：续期/推送失败在列表红字可见；同机多个入站合并一次部署少断线；通配符证书路径真迁移；过期证书不能再选来建入站。
- 中转/SOCKS/出口：模式选择和命名一致；端口冲突统一校验；失败状态可清理；部署脚本不再掩盖失败；SOCKS 远程/不支持协议入站部署时报错；出口空密码三层拦截。
- 入站/客户端：远程部署加锁防并发；部署失败如实报失败可重试；客户端同步失败可见并自动退避重试；分享地址是裸 IP 时明确警告；同机流量合并采集。
- 安装/SSH：BBR 需三项都对才报成功；核心版本核对+官方校验；SSH 总超时 15 分钟；部署改后台执行不再 504 假失败；凭据测试强制新连接。
- 更新界面：轮询与后端对齐；已移除无效的 dev 通道开关。

### 验证
- 本地测试三遍通过；GitHub CI、Docs CI、CodeQL、Release 构建（含 Windows）全绿；18 个发布资产齐全。
- 前端依赖漏洞审计（npm audit）因源站限制未核实到。

### 更新后需手动做
1. 配置企业微信消息推送 Webhook 并发送测试通知确认送达。
2. 在面板设置备份加密口令（自己保管，忘了加密备份无法恢复）。
## 全新安装 Xray 启动失败修复：启动时设置 XRAY_LOCATION_ASSET（2026-11-29，本地完成，待用户重装+真机验证）

问题：容器测试发现，全新安装后面板第一次启动时 Xray 起不来（exit 23，`failed to open geoip.dat`）。根因是 Xray 启动路径（`internal/xray/process.go` 的 `Start()`，相对路径 `bin/xray-linux-amd64`，工作目录 `/usr/local/x-ui`）从来不设 `XRAY_LOCATION_ASSET`，而默认生成的配置里有条 `geoip:private` 路由规则，Xray 一启动就要读 geoip.dat；`ensureXrayAssetLocation()`（`internal/xray/api.go:718`）只在 `ValidateOutboundConfig` / `AddOutbound` / `buildReloadableRouting` 里被调用，面板启动时还没跑过这些接口。中转机 上能自己好，是因为面板跑起来后有接口调用顺手把变量设上了，Xray 下次重试就起来了。

修复（一行调用，不回退；新二进制取代 4fcb947e…，用户只需装一次新的）：`Start()` 里在 `exec.CommandContext` 之前调用 `ensureXrayAssetLocation()`，把 `XRAY_LOCATION_ASSET` 设为 bin 文件夹的绝对路径再启动 Xray。启动路径是每次 Xray 启动（包括重启）的必经点，所以后续 `CheckConfig` 等同进程内的调用也跟着受益，不用再改别处。

验证（本地）：新增回归测试 `internal/xray/process_asset_test.go`（`TestStartSetsXrayAssetLocation`：用假 Xray 脚本代替真二进制，断言子进程继承到的 `XRAY_LOCATION_ASSET` 等于 bin 文件夹绝对路径；5 次运行全过）；`go test ./internal/xray/` 通过；`go vet`、`gofmt` 干净。直接 `xray -test` 对照：工作目录 `/usr/local/x-ui` 时失败、bin/ 时通过；设 `XRAY_LOCATION_ASSET=/usr/local/x-ui/bin` 后 Xray 正常启动（"Xray 26.10.31 started"）。

二进制：82,115,512 字节，md5 `b23d45cb7d223da2f6098301b30b0637`，v3.11.0。发布包已同步重打：`release/x-ui-linux-amd64.tar.gz` 55,813,628 字节，sha256 `a121879b45693f0e23032432ad1c92f92ac99c946cb834bd44bb60286762b2cc`（`sha256sum -c` 通过；只换了 x-ui/x-ui，x-ui.sh、服务文件、bin/ 不变）。

## 单端口规则 SNAT 修复：DNAT 之后再 MASQUERADE，纯隧道模式下转发不再挂起（2026-11-29，本地完成，待用户重装+真机验证）

问题：2026-11-29 约 19:00 真机验证发现，纯隧道模式下单端口规则的 TCP 从外网根本不通：连接能打开，但永远收不到 banner，一直挂起。根因是 DNAT 快路径只改了目的地址，没改源地址——外网包被 DNAT 到落地机公网 IP（203.0.113.20:22），落地机在纯隧道模式下默认路由是自己的公网网关，回包直接回客户端，客户端内核因源地址不对而丢弃；整机模式没这个问题，是因为落地机默认路由指回中转机，回包走隧道回来。证据：gost 日志里只有本机连接、没有任何外网客户端；PREROUTING 计数器显示外网 SYN 都被 DNAT 走了；POSTROUTING 是空的，没有任何 SNAT/MASQUERADE。DNAT 抢占转发器监听端口是快路径设计本身（TCP 走内核 DNAT，gost 仍负责非 iptables 工具的 UDP），不删 DNAT，把它修正确。

修复（包含多出口修复、审计修复 A1–A8、出口切换重启修复、隧道持久化修复、单端口 DNAT 持久化修复，不回退；新二进制取代 6163ad64…，用户只需装一次新的）：
- 每条规则在 POSTROUTING 增加一条 MASQUERADE，只匹配该规则被 DNAT 后的流量：`iptables -t nat -A POSTROUTING -p <proto> -d <landingIP> --dport <targetPort> -j MASQUERADE`，幂等写法（-C/-A），与 DNAT 行一起放进同一个每规则脚本 `/usr/local/bin/xrpanel-dnat-<id>.sh` 和同一个 `portfwd-<id>-dnat.service` 单元（单元名与 DNAT_PERSIST_ENABLED 标记保留）；协议覆盖与 DNAT 一致：TCP 一律有；工具为 iptables 且协议含 UDP 时也有 UDP。部署时脚本立即执行，SNAT 当场生效；重启后单元重放，SNAT 跟着回来。
- 取消部署时删 SNAT 行，但有共享边界：SNAT 行按（landing，目标端口，协议）匹配，两条规则指向同一个 landing:port 时 SNAT 行完全相同。取消时查数据库，只有当没有其他已部署的规则共享同一个（landing，目标端口，协议）时，才生成该 SNAT 行的 -D 删除行；否则保留。DNAT 行按监听端口匹配，天然不共享，照旧全删。查库失败时宁可保留（fail closed）：残留的 SNAT 行无害，删掉共享行会立刻断掉另一条 live 规则。删除规则仍要求先取消部署（DeleteRule 本来就这么要求），所以不会漏删。
- 重新部署幂等：脚本覆盖写，SNAT 行先 -C 检查，不会重复。

核实结论（从代码核实，不是假设）：
- 整机模式安全：落地机默认路由指回中转机（landingWGScript PostUp 的 table 200 默认路由 + fwmark），回包的目的地址是中转机 IP，走隧道回到中转机后 conntrack 同时反做 SNAT 与 DNAT 再交给客户端；MASQUERADE 只改源地址，不影响回包路径。整机模式的 MASQUERADE（-o xrpanel<N>）与本规则的 MASQUERADE 匹配的流量不相交（隧道子网 vs 落地机公网 IP）。
- 面板自身的 SSH 与探针不受影响：面板 SSH 到落地机、SOCKS5 探针、出口探针都是本机发起的流量，源地址本来就是出口 IP，MASQUERADE 是无操作；出口探针的目标是隧道地址 10.99.0.2，根本不在本规则的匹配范围（-d 落地机公网 IP）。纯隧道切换的校验 grep 是按接口名匹配 MASQUERADE（`<接口> -j MASQUERADE`），本规则不带接口名，不会误触发。
- 取舍：落地机看到的源地址变成中转机 IP，与原来整机模式的 MASQUERADE 一样；对 SSH 无影响，但远端服务如果按客户端 IP 限流，会把所有经这条规则来的连接算成一个 IP。

老规则获得 SNAT 的步骤（装完新版后）：把每条已部署的单端口规则重新部署一次（点“部署”），部署日志里应有 DNAT_PERSIST_ENABLED。不用手动 SSH。

验证（本地）：新增 7 个测试（`rule_snat_test.go`）：SNAT 行生成（TCP/UDP 按工具区分）、SNAT 行在持久化脚本里、两次部署幂等（SNAT 行只出现一次）、取消时独占则删 SNAT、共享则保留、最后一个共享规则取消时删除、不同落地/端口不算共享。go test ./internal/xrpanel/ ./internal/sub/ 通过；go test ./internal/web/service/ 除已知无关项 `TestTuicUserRoutingDoesNotDoubleCountTraffic`（沙箱禁 UDP，`sendmsg: operation not permitted`）外通过；5 个出口切换重启、7 个隧道持久化、6 个 DNAT 持久化回归测试全过；go vet、gofmt 干净；前端未动。

真机验证（装完后必须做，沙箱里无法实测转发与重启——无 CAP_NET_ADMIN/CAP_SYS_BOOT，只能验证脚本内容）：① 两条测试规则（20316 iptables、23149 gost）各重新部署一次；② 从外网测 20316/23149 能拿到 SSH banner；③ 重启 中转机，再测仍通、隧道回来、GR 仍经香港；④ 取消一条规则后重启，确认不复活；⑤ BWG 绑定与出口部署，确认 落地机 不受影响。

已知限制：非 systemd 主机 enable 只打 WARN，SNAT 重启后仍需手动恢复（与 DNAT 持久化相同）。

二进制：82,115,512 字节，md5 `4fcb947e1572e4677c529586f3730922`，v3.11.0。旧版 6163ad64… 作废，不要让人装。

## 单端口规则 DNAT 持久化修复：每条规则的 DNAT 开机自动重放（2026-11-29，本地完成，待用户重装+真机重启验证）

问题：单端口规则的转发进程本身已经抗重启——gost/realm/socat 部署时会写 `portfwd-<id>.service` 并 `systemctl enable`。但脚本里还有一条 iptables DNAT（TCP 快路径；工具为 iptables 时 UDP 也走 DNAT），部署时直接加的运行时规则，没有任何持久化，重启就丢。对 gost/realm/socat 来说丢了它只是丢了快路径（流量仍走转发进程），不断网；但对工具选 iptables 的规则，根本不建 portfwd 单元，转发全靠这条 DNAT，重启后规则彻底失效，要重新部署才回来。ufw allow 不用管：ufw 规则存在 /etc/ufw/user.rules 里，随 ufw 服务恢复，本来就持久化。

修复（包含多出口修复、审计修复 A1–A8、出口切换重启修复、隧道持久化修复，不回退；新二进制取代 3c978473…，用户只需装一次新的）：
- 每条规则部署时写一个独立脚本 `/usr/local/bin/xrpanel-dnat-<id>.sh`（幂等写法 `iptables -t nat -C … || iptables -t nat -A …`，协议覆盖和原来一致：TCP 一律有；工具为 iptables 且协议含 UDP 时也有 UDP）+ 一个 oneshot 单元 `portfwd-<id>-dnat.service`（Type=oneshot、RemainAfterExit=yes、After/Wants=network-online.target），`systemctl enable` 它，成功打印 DNAT_PERSIST_ENABLED；无 systemd 的主机只打 WARN，不中断部署。部署时立即执行一次脚本，DNAT 当场生效，不用等重启。
- gost/realm/socat 的规则同时有 portfwd 单元和 DNAT 单元（快路径也回来了）；iptables 工具的规则没有 portfwd 单元，但有 DNAT 单元，重启后靠它活过来。现有的 portfwd-<id> 单元行为一点没动。
- 取消部署时 `systemctl disable --now` DNAT 单元并删除单元与脚本，同时删掉当时的 DNAT 规则（现有行为保留）；已取消的规则重启后不复活。改端口/工具前必须先取消部署（UpdateRule 本来就这么要求），所以不会有旧 DNAT 残留。
- 重新部署幂等：单元与脚本覆盖写，DNAT 行先 -C 检查，不会重复。

老规则获得持久化的步骤（装完新版后）：把每条已部署的单端口规则重新部署一次（点“部署”），部署日志里应有 DNAT_PERSIST_ENABLED。不用手动 SSH。

验证（本地）：新增 6 个测试（`rule_dnat_persist_test.go`）：DNAT 单元与脚本的生成内容（单元名、oneshot、After、ExecStart 路径、脚本里含该规则的全部协议 DNAT 且是幂等 -C/-A 写法）、iptables 工具的规则没有 portfwd 单元但有 DNAT 单元、gost 规则同时有 portfwd 单元和 DNAT 单元、取消含 disable + 删单元/脚本 + 删规则、重新部署幂等（两次部署脚本完全相同、DNAT 行各只出现一次）。go test ./internal/xrpanel/ ./internal/sub/ 通过；go test ./internal/web/service/ 除已知无关项 `TestTuicUserRoutingDoesNotDoubleCountTraffic`（沙箱禁 UDP，`sendmsg: operation not permitted`）外通过；5 个出口切换重启回归测试与 7 个隧道持久化测试全过；go vet、gofmt 干净；前端未动。

真机验证（装完后必须做一次真实重启实测，沙箱里无法实测重启——无 CAP_NET_ADMIN/CAP_SYS_BOOT，只能验证脚本内容）：① 部署一条 iptables 工具的规则，重启中继，确认规则仍转发；② 部署一条 gost 规则，重启后 `iptables -t nat -S PREROUTING` 可见该规则的 DNAT 且转发正常；③ 取消一条规则后重启，确认不复活；④ 隧道持久化回归（更新绑定、重启后隧道回来、GR 仍经香港）。

已知限制：非 systemd 主机（如 Alpine/OpenRC）没有 systemctl，enable 只会打 WARN，DNAT 重启后仍需手动恢复；ufw allow 本来就持久化，本次未动。

二进制：82,111,416 字节，md5 `6163ad64a3df05703eada3abb0933a6a`，v3.11.0。旧版 3c978473… 作废，不要让人装。

## 隧道开机持久化修复：部署即启用 wg-quick@，重启后隧道自动回来（2026-11-29，本地完成，待用户重装+真机重启验证）

问题：2026-11-28 23:59 重启 中转机 后隧道没了（`wg show` 为空、没有 xrpanel0 接口、iptables NAT 为空），HK 节点全断，直到用户在面板点了更新绑定才恢复。根本原因：绑定部署只在当时生效——写 /etc/wireguard/xrpanel<N>.conf、执行 `wg-quick up`、加当时的 iptables/ip rule/route 命令，但从不设置开机自启（没启用 wg-quick@ 服务、sysctl 也没持久化），重启就丢了；面板数据库里的“已部署”还在，但机器上的隧道已经没了。

修复（包含多出口修复、审计修复 A1–A8、出口切换重启修复，不回退；新二进制取代 2b5715e8…，用户只需装一次新的）：
- 部署时两端都启用 `wg-quick@xrpanel<N>`（按绑定各自的接口名，纯隧道和整机两种模式都一样）：部署脚本在 `wg-quick up` 成功后执行 `systemctl enable wg-quick@<接口>`，成功打印 WG_PERSIST_ENABLED；无 systemd 或无 wg-quick@ 模板单元的主机只打印 WARN，不中断部署（隧道本身已起来，只是不抗重启，日志里能看到）。
- 整机模式的运行时状态本来就住在 WG 配置里：中继端的 XR-RELAY 链、MASQUERADE、FORWARD 规则和落地端的 table 200 规则、fwmark 规则都是 PostUp/PostDown（deploy.go 的 reservedPostUp 与 landingWGScript），wg-quick@ 启动时会自动重放——本次核实过，只差 enable 这一步，没有另起持久化机制。
- 中继端部署时设的 sysctl（`net.ipv4.ip_forward=1`、`net.ipv4.conf.all.src_valid_mark=1`）现在也写进 /etc/sysctl.d/99-xrpanel.conf 并立即应用（幂等，BBR 脚本同款写法）。落地端部署时不设 sysctl，所以没有要持久化的 sysctl；纯隧道模式的落地端除 WG 接口外没有其他运行时状态。
- 出口 gost 单元（xrpanel-egress-<id>）现在声明 `After=network-online.target wg-quick@xrpanel<N>.service` 与 `Wants=...`，重启后先起隧道再起转发；原有的 Restart=always（5 秒重试）是第二道防线——即使隧道晚到（中继也在重启、握手要等一会儿），转发也会在隧道起来后自己重试成功。
- 取消部署时两端都 `systemctl disable wg-quick@xrpanel<N>` 并删配置文件，已取消的绑定重启后不会复活。更新绑定（UpdateBindingDeploy）重跑部署，幂等地重新启用持久化。
- 部署脚本的 enable/disable 都是按绑定接口名写的，落地机（索引 0，xrpanel0）与第二个绑定（索引 1，xrpanel1）互不干扰；整机模式排他、出口切换重启修复、审计修复均不受影响。

落地机 老绑定获得持久化的步骤（装完新版后必须做一次）：在面板“隧道一键中转”页找到 落地机 的绑定，点一次“更新绑定”。这会重跑两端部署并启用 wg-quick@，不需要手动 SSH。出口的 gost 单元建议也重新部署一次（拿新的 After 排序）；不重新部署也能用——老单元已有 Restart=always，重启后隧道起来 5 秒内转发会自己重试成功。

验证（本地）：新增 7 个测试（`persistence_test.go`）：两端部署脚本含按绑定接口名的 enable、enable 在 wg-quick up 之后、sysctl 持久化行、整机 PostUp/PostDown 含 DNAT/MASQUERADE/table 200、取消脚本含 disable 且删配置、出口单元含 wg-quick@ 排序依赖、更新绑定跑两次都启用且状态保持已部署、取消绑定两端都 disable。go test ./internal/xrpanel/ ./internal/sub/ 通过；go test ./internal/web/service/ 除已知无关项 `TestTuicUserRoutingDoesNotDoubleCountTraffic`（沙箱禁 UDP）外通过；go vet、gofmt 干净。前端未动。

真机验证（装完后必须做一次真实重启实测，沙箱里无法实测重启——无 CAP_NET_ADMIN/CAP_SYS_BOOT，只能验证脚本内容）：① 点更新绑定，部署日志里应有 WG_PERSIST_ENABLED；② 重启 中转机，起来后 `wg show xrpanel0` 应有握手、GR 仍经香港出网、出口仍显示已部署；③ 如用户愿意，重启 落地机，起来后隧道与出口应自动恢复（出口单元 After 隧道）；④ 取消一个测试绑定后重启，确认隧道不复活。

已知限制：非 systemd 主机（如 Alpine/OpenRC）没有 systemctl，enable 只会打 WARN，隧道重启后仍需手动恢复；单端口规则的 iptables DNAT 规则仍是运行时状态（部署时只加规则、不进任何 PostUp），重启后会丢，下次单独修，不在本次范围；/etc/sysctl.d/99-xrpanel.conf 是全机共用文件，取消绑定时不删除（ip_forward=1 与 src_valid_mark=1 本身无害）。

## 多出口修复：每个绑定独占隧道网段/接口/IP + 出口按绑定拨号（2026-11-29，本地完成，待用户重装验证）

问题：用户新增第二个出口服务器后发现所有出口行都显示端口 1080、账号 egress，问会不会冲突。端口/账号相同本身不冲突（不同机器、密码各随机、出站标签按服务器区分），但查代码发现隧道层全是写死常量：所有绑定共用接口名 xrpanel0 和隧道地址 10.99.0.1/10.99.0.2，部署脚本 `cat > /etc/wireguard/xrpanel0.conf` 覆盖写配置，出口拨号地址 `egressDialAddress()` 对所有出口都返回 10.99.0.2。部署第二个绑定会把 落地机 的对端配置顶掉；新出口的 Xray 出站会拨到 落地机 的 gost 上、用新服务器的密码被拒绝。

修复（包含出口切换重启修复，不回退；新二进制取代 5c7a410d…，用户只需装一次新的）：
- 每个绑定分配独立的隧道身份：索引 i → 网段 10.99.0.(4i)/30、接口 xrpanel<i>、中继 10.99.0.(4i+1)、落地 10.99.0.(4i+2)（新文件 `internal/xrpanel/tunnel.go`，`TunnelParamsForIndex`；10.99.0.0/24 共 64 个槽位，索引 0–63）。绑定表新增 `tunnel_index` 列（nil=未赋值），`tunnel_subnet` 改为派生出的 /30（老行存的 /24 在补齐时改写），API 返回新增 `tunnelIndex/tunnelInterface/tunnelRelayIp/tunnelLandingIp`，中转页表格加只读“隧道”列。
- 历史绑定补齐：未赋值的老绑定按 ID 顺序取最小空闲索引并落库（落地机 的绑定最早，得 0），因此 落地机 的线上隧道（xrpanel0、10.99.0.1/10.99.0.2）原样保留，不重新部署也能继续工作。新绑定在同一个事务里分配最小空闲索引；删除后索引可复用（删除要求先取消部署，取消会清掉双端配置与密钥，部署又是双端覆盖写，所以复用的索引是干净的）。
- 出口拨号/探测/注入全部按绑定走：`egressDeployScript`/`egressProbeScript` 接 dialIP 参数；`DeployEgress`/`TestEgress` 先找该服务器的已部署绑定、取其落地 IP 再部署/探测（无绑定则明确报错）；`InjectInboundEgress` 按服务器查绑定取拨号地址（无绑定时 fail-soft 回落到 10.99.0.2 并记警告，单绑定老布局行为不变）。
- WireGuard 监听端口：新建绑定默认 51820+索引（落地机 仍是 51820）；部署时检查同中继上已有已部署绑定是否占了同一 WG 端口，占了就用中文报错拒绝（不静默顶掉）。沙箱里没法实测内核是否允许多接口同端口（`ip link add` 报 Operation not permitted，无 CAP_NET_ADMIN），所以按保守做法——每绑定不同端口，拒绝同端口部署。
- 整机模式排他：同一时间只能部署一个整机模式绑定（DNAT 链 XR-RELAY 是每中继一条共用链，DNAT 到单一落地），部署第二个（或把第二个切到整机模式）时用中文报错拒绝，绝不静默顶掉第一个。纯隧道模式可多绑定同时部署。
- 部署/取消部署按绑定隔离：脚本用各绑定的接口名、配置文件路径、隧道 IP；隧道模式部署不再碰共用 XR-RELAY 链（只有整机模式部署、或整机→纯隧道切换时才清链，切换由 SetBindingMode 传 removeChain）；取消隧道绑定不碰链、不碰 fwmark、不碰 OUTPUT restore-mark；落地机清理不再 `ip route flush table 200`（会清掉同机上另一个绑定的路由），改为按绑定定向删路由，fwmark/OUTPUT restore-mark 只在整机模式动。隧道模式的验证标记也按绑定限定（DNAT 是否还指到本绑定的落地 IP、table 200 是否还有本绑定落地 IP 的规则），另一个绑定的规则不再导致部署失败。
- 整机+隧道同中继混用：部署时 DNAT 跳过列表包含同中继上其他已部署绑定的 WG 端口（否则整机链会把新隧道的握手包 DNAT 走）；新隧道绑定部署成功后，若同中继上有已部署整机绑定，会调度一次整机绑定刷新（debounced，复用现有机制），让其线上链补上新端口。
- 远程入站端口检查：只对整机模式绑定做 DNAT 拦截（隧道绑定没有 DNAT，之前会误拦）。
- 单端口规则监听端口：部署成功后把监听端口加进中继的保留端口（否则整机链会抢规则的流量，抢到后按原端口 DNAT 到落地，目标端口就错了），并刷新同中继上的整机绑定；删除规则时按“还有没有别的需要”释放。
- 出口测试文案重复：源码里探测脚本的 handshakeHint 早已不含 "is reachable but"（两个测试断言锁定），用户看到的重复来自服务器上跑的老二进制；新二进制自带已修好的文案。

验证（本地）：go test ./internal/xrpanel/ ./internal/sub/ 通过；go test ./internal/web/service/ 1278 通过、1 失败是已知无关项 `TestTuicUserRoutingDoesNotDoubleCountTraffic`（沙箱禁 UDP，`sendmsg: operation not permitted`，与本次改动无关）；出口切换重启的 5 个回归测试全过；go vet 三个包通过；gofmt 干净；前端 tsc/lint/build 通过，vitest unit+components 2180/2180 全过（229 文件）。新增 12 个测试（`tunnel_test.go`）：索引推导、老绑定按 ID 补齐 0/1 且落库、新建分配与 WG 端口默认、删后复用最小空闲、双出口注入各拨各的地址、脚本隔离（xrpanel1/10.99.0.5/10.99.0.6、不含 10.99.0.1/10.99.0.2/xrpanel0）、整机第二绑定被拒、WG 端口冲突被拒、隧道取消不碰共用链、远程端口检查忽略隧道绑定、规则监听端口保留与释放、出口部署/探测脚本绑自己的隧道地址、切整机模式被拒且模式不变。

装完后真机验证：① 部署第二个出口（新服务器），确认部署成功、测试连接返回延迟；② GR 仍经香港出网（落地机 隧道不受影响）；③ 新建/改一个入站选新出口，确认经新服务器出网；④ 第二个绑定部署期间 落地机 隧道不断（GR 不掉线）；⑤ 尝试部署第二个整机模式绑定，确认被中文错误拒绝且第一个绑定不受影响。

二进制：82,103,224 字节，md5 `2b5715e8e7a57745bc907a6606d2bfcc`，v3.11.0。旧版 5c7a410d… 作废，不要让人装。

已知限制：隧道池 10.99.0.0/24 最多 64 个绑定；WG 端口默认 51820+索引，手动改成相同端口会被部署检查拒绝；若数据库里在本次构建之前就已存在两个已部署的整机模式绑定（旧版本不拦），新版本的排他检查只拦新部署，不自动修历史状态——先取消其中一个再操作；订阅改写里整机映射按落地地址取第一条（见审计条目 B2）。

## 全面审计：单份硬编码/共用全局状态（2026-11-29，与多出口修复同批本地完成）

逐项查了 internal/xrpanel/ 全部常量、systemd 单元名、iptables 链、文件路径、Xray 标签、订阅改写、保留端口、SSH ControlMaster、定时任务与前端。定级：(a) 真实冲突/隐患——本次一并修复并加测试；(b) 设计上就是单份——注明；(c) 不是问题。

(a) 已修复：
- A1 隧道寻址写死（本条目上文）：接口名、隧道 IP、配置文件路径、出口拨号地址全部按绑定。
- A2 隧道模式部署/取消碰共用 XR-RELAY 链：部署前无条件 `-F/-X XR-RELAY` 会清掉已部署整机绑定的链；取消也一样。现按模式隔离（见上文 removeChain）。
- A3 落地机清理共享 table 200：`ip route flush table 200`、fwmark 规则、OUTPUT restore-mark 的增删是全局的，一个绑定的部署/取消会清掉同机上另一个绑定的路由。现全部按绑定定向删，fwmark/restore-mark 只在整机模式动。
- A4 隧道模式验证标记全局化：`TUNNEL_DNAT_ABSENT` 查 PREROUTING 是否含 XR-RELAY、`TUNNEL_ROUTE_RESTORED` 查是否还有任何 lookup 200，另一个绑定的规则会让部署误失败。现按本绑定落地 IP 限定。
- A5 整机链抢新隧道握手：整机绑定的 DNAT 跳过列表只含自己的 WG 端口，新隧道绑定的握手包（新 WG 端口）会被 DNAT 到整机落地。现部署时把同中继上其他已部署绑定的 WG 端口并进跳过列表，并调度整机绑定刷新。
- A6 远程入站端口检查不分模式：隧道绑定没有 DNAT，旧代码仍按 DNAT 拦截其 relay 上的端口。现只对整机模式拦截。
- A7 单端口规则监听端口不在保留列表：整机链会抢规则的流量（且按原端口 DNAT，目标端口错）。现部署规则时保留监听端口并刷新整机绑定，删除规则时按需释放。
- A8 WG 监听端口共用 51820：见上文（默认 51820+索引 + 部署检查）。

(b) 设计上单份（注明）：
- B1 订阅整机映射按落地地址取第一条：两个整机绑定同落地、不同中继时，第一条胜出。整机排他规则让“两个已部署整机绑定”不再出现，所以整机映射无歧义；整机绑定 + 单端口规则同落地时整机映射优先（端口改写丢失）——不要把单端口规则和整机绑定配在同一落地、不同中继上。
- B2 config.json 单文件：面板本机只有一份 Xray 配置，是集中式模型的设计。
- B3 `defaultBindingRefresher` 包级单例调度器：设计如此，刷新串行化；本次把它从包级初始化改成 sync.Once 懒初始化（原初始化与 Service.DeployBinding 互相引用形成初始化循环，Go 编译器拒绝）。
- B4 `xr_relay_config` 单行（id=1）：策略单例，设计如此。
- B5 面板管理的 known-hosts 文件 `/etc/x-ui/xrpanel_known_hosts` 是共享追加文件：设计如此，ssh 追加写入。
- B6 30s tick、流量统计、在线用户、IP 记录只读本机 Xray：集中式模型的设计（远程入站已迁回本机）。

(c) 不是问题：
- C1 SSH ControlMaster socket 按服务器区分（`xrpanel-ssh-%C-<serverId>`，%C 是连接参数哈希）。
- C2 systemd 单元名全带 id 后缀：`xrpanel-egress-<id>`、`xrpanel-inbound-<id>`、`portfwd-<id>`、`socks5-<id>`；realm 配置 `/etc/realm/rule-<id>.toml`、Nginx `xrpanel-<id>.conf`、证书 `/etc/xrpanel/certs/inbound-<id>.*`、远程入站配置 `/etc/xrpanel/inbounds/<id>.json` 也一样。
- C3 出口 gost 只绑隧道 IP，从不绑 0.0.0.0。
- C4 Xray 标签唯一且顺序确定：`xr-egress-<serverId>`（一出口服务器一个 outbound）、`xr-socks5-<id>`（一行一个）；规则顺序固定为每客户端 SOCKS5 → 每入站出口 → 模板规则，注入按标签前缀幂等去重。
- C5 reserved_ports 按服务器存、按绑定刷新、隧道模式按绑定跳过。
- C6 单端口规则端口冲突按中继检查（监听端口 + SOCKS5 端口）。
- C7 前端表格全用 `rowKey="id"`，无按端口做 key、无“只有一个出口/绑定”的假设。
- C8 远程入站单元/配置按入站 id。

## 出口切换不触发 Xray 重启的修复（2026-11-29，本地完成，待用户重装验证）

问题：改入站出口（或新建带出口的入站）后，面板走热更新路径只换入站本身，不重启 Xray，出口的 socks outbound + 路由规则进不了配置，入站继续直出。GR 设了 落地机 出口仍走美国就是这个原因，重启 Xray 后恢复香港。
修复：UpdateInbound 在出口字段变化（设置/更换/清掉）时强制 needRestart=true；addInbound 在新建带出口的入站时强制 needRestart=true；之后 30 秒内的定时任务重启 Xray 重新生成配置。新增 5 个回归测试（改出口/清出口/新建带出口强制重启，无出口变化不强制）。
新版本：82,058,232 字节，md5 5c7a410dc548d5087547d90693e5e02a，v3.11.0。旧版本 09183167… 作废。

## Xray 集中式：出口（egress）+ 迁移 + 纯隧道模式（2026-11-29，本地完成，待用户重装验证）

用户 2026-11-29 01:22 确认：把 XRPanel 改成 Xray 集中式——所有入站跑在面板本机（中转机）的 Xray 上，落地机 不再跑 Xray，只当出口；解决远程节点流量/在线/IP 全看不见、月限管不住、改客户端关联不触发远程重部署、MASQUERADE 让落地 Xray 看到的全是 10.99.0.1 这四个问题。

### 1. 出口（egress）模型

- 出口就是一台 XRPanel 服务器（复用 XRServer），新表 `xr_egresses`（一台服务器一个出口）：面板经 SSH 在上面部署 gost SOCKS5 转发，监听在隧道地址 10.99.0.2（不是 0.0.0.0，外网够不着），带账号密码（用户名默认 egress，密码没填就随机生成 20 位字母数字，AES 加密存，API 只返回 configured 标志），systemd 单元 `xrpanel-egress-<id>`、开机自启；部署用 `systemctl restart`（不是 enable --now，复用 2026-11-28 21:12 的教训），部署完从面板本机经隧道探活（复用 SOCKS5 测试按钮的探活逻辑：TCP 延迟 + python3 有就做 SOCKS5 握手），探活失败不标记已部署。
- 部署前置：该服务器必须已有已部署的绑定（隧道通），否则报清楚的错误；端口校验：1-65535、不是系统端口（3500/2096/SSH/WireGuard）、不是任何入站的监听端口。
- 取消/删除守卫：还有入站用这个出口时拒绝，列出入站（否则那些入站会悄悄变直出）；删除还要求先取消部署。

### 2. 入站“出口”选择

- 入站行新增 `xr_egress_server_id`（0=直出，>0=出口服务器 id，落库；与 `xrTargetServerId` 不同，后者是不落库的请求字段）。编辑入站时后端 UpdateInbound 逐字段拷贝里加了这一项。
- 中转机 的 Xray 配置里，按入站 tag 加一个 socks outbound（tag `xr-egress-<serverId>`，一个出口服务器一个 outbound，多入站共用）+ 一条路由规则（入站 tag → 该 outbound），复用 `socks5_egress.go` 的 InjectSocks5Egress 模式，幂等（按 `xr-egress-` 前缀去重）。规则插在每客户端 SOCKS5 规则（`xr-socks5-*`）之后、模板规则之前，所以每客户端出口永远优先于每入站出口。保存入站/改出口/部署出口/迁移后都重载本机 Xray。
- 注入是 fail-soft：出口未部署、入站被禁用、入站没 tag、协议是 MTProto/AmneziaWG/TUIC（不跑在本机 Xray 里）时跳过并记日志，不破坏配置生成。

### 3. 迁移（面板里分步做，每步可验证、可回滚）

- 迁移（POST /migrations/migrate-inbound/:inboundId，body {egressServerId}）：先决条件全在改任何东西之前检查——入站必须是远程入站、出口存在且已部署、有已部署的绑定连着面板本机与出口服务器、从面板本机探活出口通过；任一不满足都停下来报清楚、不改任何东西。然后原地翻转：同一个 DB 行，ID、端口、协议、UUID、客户端、流量记录全保留，只是 target 改成本机 + 出口选 落地机；远程行不删，状态改成新增的 `migrated`（当回滚记录），旧的远程单元继续在目标机上跑当回滚；最后重载本机 Xray，重载失败则把 DB 翻转回滚、报错（面板不留在半迁移状态）。订阅不用变（地址本来就是 中转机 的）。
- 回滚（POST /migrations/rollback-inbound/:inboundId）：旧单元还在就把远程行翻回 deployed、清出口、重载 Xray；旧单元已经没了就从面板 DB 重新部署一次（走 DeployRemoteInbound）；远程行已删（清理过）则无法回滚，报错说明要重新远程部署。
- 清理旧单元（POST /migrations/cleanup-inbound/:serverId/:inboundId）：只针对 migrated 的入站，删目标机上的旧单元+配置+证书，删跟踪行。这是不可逆点，之后回滚只能重新远程部署。清理前必须先验证迁移后的节点（见验证清单）。
- 防误操作：DeployRemoteInbound 拒绝重新部署已迁移的入站（报错“先回滚”），否则本机和远程会出现两个活副本、流量分裂。

### 4. 纯隧道模式（关键正确性）

- 绑定新增 `Mode` 字段（"whole"=整机中转默认，"tunnel"=纯隧道；老行空值按 whole 处理）。切换接口 POST /relay-bindings/set-mode/:id，body {mode}。
- 隧道模式：WireGuard 保持，DNAT + MASQUERADE 去掉（中转机脚本不再写 XR-RELAY 链和 MASQUERADE/FORWARD 规则，部署前清理会把旧规则删干净）；落地机默认路由恢复走自己的公网网口（不再加 table 200 策略路由，部署前清理会把旧规则删干净），出口 IP 是香港，隧道本身不受影响。
- 切换守卫：切纯隧道时该落地机上不能还剩任何已部署的远程入站（它们还靠 DNAT 到达落地机），否则列出入站并拒绝。切换时先存模式、再对已部署的绑定重部署一次（UpdateBindingDeploy），脚本自带验证标记：中转机 TUNNEL_DNAT_ABSENT / TUNNEL_MASQ_ABSENT / TUNNEL_WG_OK、落地机 TUNNEL_ROUTE_RESTORED，缺一个就报错、绑定记 failed、日志留全（模式字段已记下意图，修好后点更新绑定可重试）。
- 自动更新绑定跳过隧道模式绑定：deployedBindingIDs 只返回 whole 模式的绑定；隧道模式没有 DNAT 可刷新，重跑部署只会无故抖动隧道（wg-quick down/up）。保留端口同步仍覆盖隧道绑定的中转机（无害，万一切回整机模式时正确）。
- 取消绑定（CancelBinding）两种模式都照常工作：拆隧道 + 清掉所有规则。

### 5. 前端

- 入站表单加“出口”下拉框（本地入站时显示，远程目标时隐藏；新建和编辑保存时都带 xrEgressServerId，漏带会清零）。
- 服务器页能看到出口状态（隧道通不通、转发通不通）与部署/测试/取消/删除入口、部署日志。
- 中转页显示绑定模式，可切换整机/纯隧道，日志可见。
- 入站行操作加“迁移到本地”（远程已部署时显示），迁移 Modal 里选出口服务器、看步骤/检查项/日志，可回滚、可清理旧单元；migrated 状态显示“已迁移”。

### 保留与不动的东西

- 远程入站 SSH 部署代码保留（功能还在）；整机绑定功能保留；SOCKS5 A 方案不动；订阅重写做兜底。
- 之前四项改动的行为保留：序号列、部署到远程、删入站释放端口、添加服务器按钮位置。

### 验证（后端，本地全部通过）

- go test ./internal/xrpanel/ ./internal/sub/ -count=1 通过；go vet ./... 通过；gofmt 干净；go build 通过。
- 新增测试 34 个（39 个用例）：egress_test.go 23 个（注入 8 个：单入站 outbound+rule、两入站共用一个 outbound、幂等、SOCKS5 规则优先、未部署跳过、无出口跳过、禁用跳过、缺表不 panic；脚本 7 个：中转机/落地机两种模式的脚本断言、出口部署/取消/探活脚本；service 8 个：默认值、一机一出口、端口冲突、部署要求已部署绑定、部署后从本机探活、探活失败记 failed、测试连接、取消/删除守卫）+ migration_test.go 11 个（迁移翻转与重载、5 个先决条件子测试、重载失败回滚、回滚（单元在/单元没了重部署）、清理旧单元、切换守卫、切换重部署、缺标记失败、隧道模式不进自动刷新、已迁移拒绝重部署）。
- 前端验证待前端子代理完成后补：tsc、lint、build、vitest unit+components（storybook 项目跑不起来是本机已知缺口，Playwright chromium 没装）。

### 二进制

- 本次二进制：82,058,232 字节，md5 `09183167aeb00746e001a33c9fc4f861`，v3.11.0。旧版 a584c7ee… 作废，不要让人装。
- 前端验证：tsc 通过、lint 0 警告 0 错误、前端 build 通过（6.95s）、vitest unit+components：子代理跑 2180 个测试全部通过（229 个文件；新增前端测试 16 个：`src/test/xrpanel-centralized.test.ts` 9 个、`xrpanel-centralized-form.test.tsx` 3 个、`xrpanel-centralized-pages.test.tsx` 4 个）；父代理独立重跑一次为 2179/2180，唯一失败是 `client-bulk-calendar-renewal.test.tsx` 的一个用例 `TestTimeoutError: Test timed out in 5000ms`——客户端批量续费（本次未动的区域），单独跑通过（2.8s），是全量套件在 1.5 核机器上跑 10 分钟时的负载超时抖动，不是断言失败；第一次全量跑的 2 个失败同样未复现（同类抖动）。注意：vitest 的 storybook 项目（36 个 story 文件）在这台虚拟机上跑不起来——Playwright 的 chromium 从来没装过，是这台机器预先就有的环境缺口，和本次改动无关。
- 回归说明：第一次完整套件跑出 3 个失败，其中 2 个是前端改动引起的——InboundFormModal 打开时新增的服务器/出口/远程行 GET 抢占了 `inbound-form-modal.test.tsx` 里两个回落测试的 `mockResolvedValueOnce`（它们假设“打开后第一次 GET 就是回落列表”）；修法是按 URL 钉住回落接口的新 helper `stubFallbackListOnce`（只改了测试文件，回落行为的断言本身没变，附带修了一个 `async ((...) => ...)` 的语法错误）。重跑完整套件后 2180 全过；第 3 个失败在重跑中未复现，疑似首轮高负载下的偶发抖动。

### 已知限制

- 隧道 IP 是固定的（10.99.0.1/10.99.0.2，所有绑定共用），一个中转机挂多个落地机时隧道地址会冲突——是原有实现就有的限制，本次没改。
- 出口监听只绑 10.99.0.2；若绑定的 TunnelSubnet 被改成别的网段，脚本仍用固定地址（原有实现同样用固定常量）。
- 节点同步（上游节点）来的入站 payload 里没有 xrEgressServerId，走 UpdateInbound 时会被清零；XRPanel 远程入站不走节点同步，影响极小。
- 手动在服务器编辑里加的保留端口、如果没有入站在用，删入站释放逻辑仍会按规则释放（上批已知取舍，未变）。
- 本机 Xray 的 SOCKS5 探活在面板本机上跑：探活脚本依赖 nc/python3/bash /dev/tcp 三级回退（与 SOCKS5 测试按钮同一份逻辑）。

### 待真机验证（装机后，用户在面板里的操作顺序）

1. 服务器页：在 落地机 上新建出口并部署，点“测试连接”看到通、延迟多少毫秒；确认 gost 单元在 落地机 上是 active（systemctl status xrpanel-egress-<id>）。
2. 先迁 HK-2：入站行操作“迁移到本地”，出口选 落地机；手机用原来的 HK-2 节点连上，出口 IP 必须是香港（落地机 的 IP 203.0.113.20），速度正常；面板里 HK-2 的流量开始计数、客户端在线状态可见、IP 记录是真实客户端 IP（不是 10.99.0.1）；限速/月限对 HK-2 生效。
3. 再迁 HK-1：同上验证一遍。
4. 中转页：把绑定切成纯隧道（此时两个远程入站都已迁完，守卫应放行）；切完确认：中转机:3500 仍是 中转机 自己的面板、US-1 正常、HK-1/HK-2 正常且出口仍是香港；落地机 上 `ip rule show` 没有 table 200、中转机 上 `iptables -t nat -S PREROUTING` 没有 XR-RELAY；`wg show xrpanel0` 两端都有握手。
5. 清理旧单元：两个入站各点一次“清理旧单元”，落地机 上 `systemctl list-units | grep xrpanel-inbound` 为空、/etc/xrpanel/inbounds/ 下无残留；清理后回滚入口消失（预期）。
6. 回滚演练（可选，先迁 HK-2 后、切纯隧道前做一次）：点“回滚”，HK-2 回到远程、出口清掉、手机仍能连；再重新迁移一次。
7. 之前待验证的项仍待验证：SOCKS5 A 方案部署后手机原节点出口变落地 IP、取消恢复、新本地入站自动更新绑定、远程入站一次干净部署、订阅刷新/地址统一到域名、BBR 按钮、Xray+sing-box 按钮、删远程入站清理残留单元、无 3X-UI 服务器上的远程节点。

## 新建远程入站与部署分开 + 入站序号列 + 删除释放保留端口 + 服务器页按钮换位（2026-11-28，本地完成，待用户重装验证）

用户 2026-11-28 23:06–23:19 确认的三项 + 23:32 追加的第四项，一起做。

### 1. 新建远程入站和部署分开

- 背景：用户正常顺序是先建入站、再建客户端、再决定客户端关联哪几个入站、最后部署；旧逻辑是新建远程入站立刻部署，没客户端就报错、还把刚建的入站整行删掉（回滚），空入站根本建不出来。本地入站本来就没有这个限制。
- 现在：新建远程入站时有 ≥1 个启用客户端关联就按原来立刻部署；没有客户端就留行、状态未部署，提示“先添加客户端再部署”，不报错、不删行；任何原因的部署失败都不再删除入站行，远程部署行记 failed，可在列表里重试。部署失败的返回是成功 + 提示语（不是报错），这样新建表单会关闭、列表会刷新，行保留。
- no-clients 检查只留在点部署的时候（DeployRemoteInbound → BuildRemoteInboundConfigWithClients，报错文案不变）。
- 顺手补了一个缺口：远程部署接口（POST /panel/api/xrpanel/remote-inbounds/deploy）之前存在、但界面上没有任何入口可以调用它，新建时自动部署是唯一的部署触发点。入站列表行操作里加了“部署到远程”菜单（只在远程状态 pending/failed 时显示，部署中禁用），点它调这个接口；新建时也会写一条 pending 的远程部署行，把目标服务器记下来（入站行上的目标服务器字段不落库），这样按钮才知道往哪台机器部署。
- 翻译：新增 `pages.inbounds.toasts.inboundCreatePendingClients`（“入站已创建，先添加客户端再部署”）、`inboundCreateDeployFailed`（“入站已创建，但远程部署失败”）、`serialNumber`（“序号”）、`deployRemote`（“部署到远程”），14 个语言文件都补了（zh-TW 是真翻译，其余 11 个语言用英文兜底）。

### 2. 入站列表 ID 列改成序号

- 该列按当前列表的显示顺序（排序+筛选后）实时算 1..N，删了 7，后面的 8、9 自动变成 7、8；翻页接着顺延（(当前页-1)*每页条数 + 页内下标 + 1）。标题改成“序号”。
- 真实数据库 ID 一处都不动：排序仍按真实 ID 排；编辑表单/详情里原有的真实 ID 保留不动；分页是受控分页（current + onChange），序号跟着分页走。移动端卡片也从 `#{record.id}` 改成页内序号。

### 3. 删除入站释放保留端口并更新绑定

- `ports.go` 新增 `RemoveReservedPort`（与 AddReservedPort 对称）；新增 `port_release.go`（ReleaseDeletedInboundPort 等）：删入站时把该入站的端口从保留端口里去掉，满足全部条件才放：该服务器上没有别的入站还在用这个端口；不是系统端口（面板 3500、订阅 2096、SSH、WireGuard）；不是该服务器上单端口规则的监听端口；不是该服务器上的 SOCKS5 端口。
- 释放范围与当初加的范围镜像：本地入站 → 所有已部署绑定的中转机；远程入站 → 部署目标服务器（目标 serverId 在 CancelRemoteInbound 删跟踪行之前取到）。
- 释放后触发一次绑定更新，复用新建时同一个后台刷新（ScheduleBindingRefreshAfterLocalInbound，5 秒防抖合并），单个删和批量删都算，批量删也只合并刷新一次。
- 已知取舍：之前在服务器编辑里手动加的保留端口、如果没有入站在用，按上述规则也会被释放。
- 新增测试：`port_release_test.go` 4 个测试函数、9 个用例（TestReleaseDeletedInboundPort 的 6 个子测试：本地释放、别的本地入站共用端口时保留、远程只在目标机释放、单端口规则监听端口保留、SOCKS5 端口保留、系统端口永不释放；另有 TestReleaseInboundPort、TestRemoteDeployHasClients、TestRecordRemoteInboundStatus）。

### 4. 服务器集中管理页“添加服务器”按钮换位

- 只动这一个按钮：`XrPanelPageShell` 加可选 prop `extraPosition?: 'top' | 'bottom'`（默认 'top'，现有行为不变）；`'bottom'` 时标题卡片改成 flex 行布局：左侧标题+说明文字，右侧 extra 放在说明文字那一行右对齐。ServersPage 传 `extraPosition="bottom"`。
- RelayPage 的“刷新”、NginxPage 的“新建代理”没动，仍在右上角。按钮本身样式、文字、点击行为没变（还是打开添加服务器表单）。

### 附带修：侧边栏标题键 + i18n 死键

- 上一批侧边栏重命名把四个新名字当成裸中文顶层 key（`服务器集中管理` 等）写进 en-US/zh-CN 翻译文件，i18n 死键测试失败（裸中文串在代码里是字符串字面量、扫不到 token；其余 12 个语言也没补）。这次把四个 titleKey 改成 `menu.xrServers` / `menu.xrRelay` / `menu.xrSocks5` / `menu.xrNginx`，14 个语言文件都补了对应条目（zh-CN 中文原文、zh-TW 繁体、其余英文兜底），裸中文顶层 key 删掉；侧边栏显示的名字一个字没变。
- 顺手删了死键 `menu.sponsors`（Sponsor 入口早已从侧边栏去掉，key 没人引用；/sponsors 接口不受影响）。

### 验证与二进制

- 本次二进制：81,947,512 字节，md5 `a584c7eead0812fa2fb14d9b4d314db8`，v3.11.0。本地验证：go test（xrpanel + sub）通过、vet 通过、gofmt 干净、go build 通过、tsc 通过、lint 0 警告 0 错误、前端 build 通过、vitest 的 unit + components 两个项目全部通过（226 个文件 / 2164 个测试，0 失败）。新增测试 12 个（后端 9 + 前端 3：`frontend/src/test/inbound-sequence.test.ts` 3 个序号用例）。
- 注意：vitest 的 storybook 项目（36 个 story 文件）在这台虚拟机上跑不起来——Playwright 的 chromium 从来没装过，`npx playwright install chromium` 两次下载都失败（Chrome for Testing CDN 下载失败，code=1），是这台机器预先就有的环境缺口，和本次改动无关；unit/components 的 2164 个测试全部通过，没有失败的测试。

### 待真机验证（装机后）

- 新建远程入站：没客户端时建成功、状态未部署、提示“先添加客户端再部署”，行不消失；加客户端、关联后点“部署到远程”，远程机上起单元、订阅能用；部署失败时行保留、状态 failed、能重试。
- 序号列：删一个入站后后面的号自动往前进一位；翻页后序号接着顺延；排序、筛选后序号按当前显示顺序算；真实 ID 在编辑表单里不变。
- 删除释放端口：删入站后该端口立即从对应服务器的保留端口里消失，绑定自动更新一次；别的入站共用端口、单端口规则、SOCKS5、系统端口（3500/2096/SSH/WireGuard）不被释放；批量删多个入站只合并刷新一次。
- 服务器页按钮：“添加服务器”在说明文字那一行右侧；Relay 页“刷新”、Nginx 页“新建代理”仍在右上角；按钮点开还是添加服务器表单。
- 侧边栏：四个新名字显示正常（中文界面中文、英文界面英文），点进去是对应页面。
- 之前待验证的项仍待验证：SOCKS5 A 方案部署后手机原节点出口变落地 IP、取消恢复、新本地入站自动更新绑定、远程入站一次干净部署、订阅刷新/地址统一到域名、BBR 按钮、Xray+sing-box 按钮、删远程入站清理残留单元、无 3X-UI 服务器上的远程节点。

# XRPanel CHANGELOG

XRPanel 在 3x-ui fork 上的改动记录（与上游 3x-ui 分离记录）。各模块代理只写自己负责的部分。

## SOCKS5 改 Xray 路由方式 + 侧边栏重命名 + 新建入站自动更新绑定（2026-11-28，本地完成，待用户重装验证）

用户 2026-11-28 21:35 确认 A 方案、21:40 说“暂时没有了，先改吧”，三项一起做。

### 1. SOCKS5 改 A 方案：Xray 路由方式（主项）

- 背景：用户原来的做法是新建入站 + 新建客户端，再在中转机 Xray 里建一个 socks 出站（指向落地 SOCKS5）加一条路由规则（这个用户 + 这个入站 → 这个 socks 出站），手机继续导原来的 VMess/VLESS 节点，流量就从落地出去了。旧版 XRPanel SOCKS5 用的是 gost 独立监听，手机得改连 SOCKS5 节点，而且表单里选的客户端/入站只存了记录、没真的接管流量，达不到效果。
- 现在部署（`Service.DeploySocks5`，`internal/xrpanel/service.go`）做的事：用 clientId 查客户端邮箱、用 inboundId 查入站 tag；中转机必须是面板本机（`isLocalServer`：127.0.0.1/localhost/本机网卡 IP/解析到本机的域名），不是本机就明确报错、不部署；先复用现有探测从中转机测落地 SOCKS5 是否通、握手是否过，不通就明确报错、不改 Xray 配置；再删掉老版本留下的 gost 单元 `socks5-<id>.service`；把行标为已部署、重启 Xray——重启时 `GetXrayConfig`（`internal/web/service/xray.go`）会注入这条的出站 + 路由规则；重启失败则行回滚为失败。取消部署反过来：行先回 pending（注入随即消失）、重启 Xray、再清残留 gost 单元。永远不碰落地机。
- 注入（`internal/xrpanel/socks5_egress.go`，`InjectSocks5Egress`，在 `GetXrayConfig` 里 `injectNodeEgresses` 之后调用）：已部署且中转机是本机的每条 SOCKS5，往面板本机 Xray 配置里加一个出站 `{protocol: "socks", tag: "xr-socks5-<id>", settings: {servers: [{address: SocksIP, port: SocksPort, users: [{user, pass}]}]}}`，和一条路由规则 `{type: "field", user: [客户端邮箱], inboundTag: [入站 tag], outboundTag: "xr-socks5-<id>"}`，规则插在模板规则前面（兜底之前）。按 tag 幂等：注入前先删掉同 tag 的旧出站/旧规则，重复部署只替换、不重复加。失败时软处理：缺表、JSON 解析失败、某行解析不出来都只记日志、跳过那行，不让一条坏记录拖垮整个 Xray 配置。`SocksIP` 仍是手动填写的落地 IP，不查服务器表、不 SSH 落地机。
- 重启路径：`Service` 新增 `XrayReloader func() error` 字段，`routes.go` 的 `RegisterRoutes` 多一个 `xrayReloader` 参数，`web.go` 传入 `s.xrayService.RestartXray(false)`（不强制，热应用出站/路由；配置没变时 `RestartXray` 自己会跳过）。不用 `internal/web/service` 直接调用是为了不造成 import cycle（`internal/database` 引用 xrpanel），所以用回调传进来；没接线时部署会明确报错、不静默记已部署。
- 旧 gost 部署代码已删：`Deployer.DeploySocks5`、`socks5ListenURL`、`socks5ForwardURL` 不存在了；`Deployer.CancelSocks5` 只剩删残留单元；`socks5IsDirect` 仍用于探测脚本；“测试连接”按钮原样保留（从中转机探测，返回延迟/握手结果）。
- 列表与文案：SOCKS5 列表的“连接信息”列改成“路由关系”，显示 `客户端邮箱 → 入站 → 落地出口 IP:端口`，不再把落地 IP 写成“要连的地址”；页面说明、删除确认、底部提示同步改成路由方式的说法。密码后端永不回显，路由关系里不显示密码。
- 已知限制：中转机不是面板本机时，现阶段部署明确报错、不部署（那台机器的 Xray 配置不在本面板手里，没法注入）。之前已部署的老 gost 条目：重装后在面板里对它点一次“启动”（重新部署），部署会先删 gost 单元、再按新方式走路由；如果不重新部署，它还是旧 gost 监听。
- 本次二进制：81,927,032 字节，md5 `0341b4506fe6081a792a09b19a20704f`，v3.11.0。本地验证：go test（xrpanel + sub）通过、vet 通过、gofmt 干净、go build 通过、tsc 通过、lint 0 警告 0 错误、前端 build 通过；新增测试 14 个 SOCKS5 相关（出站 JSON、路由规则、重复部署不重复、取消删干净、落地不通不改配置、中转机非本机明确报错、缺 reloader 明确报错、缺表/nil 库不崩）。

### 2. 侧边栏重命名（只改文案，路由/key 不动）

- `panelRoutes.tsx` 的 titleKey：XRPanel 服务器 → 服务器集中管理；XRPanel 中转 → 隧道一键中转；XRPanel SOCKS5 → SOCKS 一键中转（用户写的 Sokes 是 SOCKS 的笔误，用正确拼写）；XRPanel Nginx → Nginx。分组名“XRPanel 中转”（`AppSidebar.tsx:367`）不在用户列表里，没动。四个页面内部标题同步改成新名字。
- titleKey 本来是裸中文串、不是 i18n key，导航契约测试（`navigation-contract.test.tsx` 的“translates every title key”）之前对这四条路由就是失败的；这次把四个新名字补进 `internal/web/translation/en-US.json`（英文翻译）和 `zh-CN.json`（中文原文），该测试现在通过。另外命令面板关键词（`PALETTE_KEYWORDS`）之前也缺这四条路由，顺手补上，导航契约 4/4 通过。

### 3. 新建入站后自动更新绑定

- 本地入站新建成功后（`internal/web/controller/inbound.go` 的 `addInbound`，`targetServerID == 0` 时），自动在后台对所有已部署的整机绑定执行一次“更新绑定”（`UpdateBindingDeploy`，就是手动按钮做的那件事），不用用户再点。
- 触发条件与现有的“新建入站自动加保留端口”一致：只对本机入站触发（远程入站 `targetServerID > 0` 不触发，它的流量本来就要 DNAT 到目标机）；刷新集合是所有已部署绑定——与 `ReserveInboundPortOnDeployedRelays` 保留端口的集合相同（中转机是别的服务器也没关系，`DeployBinding` 本来就 SSH 过去重部署）。范围只做新建，不做改端口、删入站。手动“更新绑定”按钮保留。
- 防抖/合并（`internal/xrpanel/binding_refresh.go`，包级单例 `defaultBindingRefresher`——控制器每次新建一个 `Service`，防抖器放实例里会丢触发）：触发后等 5 秒再跑，连续新建多个入站只合并执行一次，不会每次把隧道弹一次；刷新串行执行，不会两路同时部署。后台跑，不阻塞新建入站的返回。
- 失败可见、不静默：`DeployBinding` 本身失败时就在绑定行上记 failed 状态 + 完整日志，调度器里再记一行日志。新增测试 5 个（触发集合、防抖合并、多绑定一次刷新、无已部署绑定不触发、nil 库不崩）。

### 待真机验证（装机后）

- SOCKS5：选客户端 + 入站部署后，手机导原来的 VMess/VLESS 节点，出口 IP 必须是填的落地 IP；“测试连接”返回延迟毫秒数；落地 SOCKS5 停掉时部署明确报错且 Xray 配置不变；取消部署后该客户端恢复原出口、配置里无残留出站/规则；中转机选非本机服务器时明确报错；旧 gost 条目重新部署一次后出口变落地 IP。
- 侧边栏：四个新名字显示正常，点进去是对应页面；英文界面下四个名字显示英文翻译。
- 自动更新绑定：新建本地入站后，几秒内绑定自动重新部署一次（绑定日志里有记录），新入站端口不再被 DNAT 转走；连续新建多个入站只合并刷新一次；远程入站新建不触发；绑定刷新失败时绑定行显示 failed + 日志。
- 之前待验证的项仍待验证：远程入站一次干净部署、订阅刷新/地址统一到域名、BBR 按钮、Xray+sing-box 按钮、删远程入站清理残留单元、无 3X-UI 服务器上的远程节点。

## 重新部署不重启的 bug（2026-11-28 21:12，本地完成，待用户重装验证）

- 真机反馈：SOCKS5 已部署、状态运行中，手机客户端连上后出口还是中转机 IP，不是填的落地 IP。根因：部署脚本写完单元文件后用的是 `systemctl enable --now`，这个命令只会在服务没跑的时候启动它；如果该服务已经在跑（比如这条 SOCKS5 之前用旧版部署过、跑的是不带 `-F` 的直连进程），重新部署只改了磁盘上的单元文件，跑着的进程还是旧的，面板却显示部署成功、运行中。磁盘上的新文件带 `-F`、跑着的旧进程不带，出口自然还是中转机。
- 修复：三处部署脚本（SOCKS5、单端口规则、远程入站）一律改成 `systemctl enable` + `systemctl restart`，重新部署一定重启、一定用新文件。SOCKS5 测试里加了断言：部署脚本必须含 `systemctl restart socks5-7.service`；远程入站测试的断言同步改掉。
- 用户当前这条不用等重装也能马上修：面板里对这条点“停止”，再点“一键部署”，单元会被删掉重建、进程是新起的带 `-F` 的，出口就是落地 IP。如果这样之后手机上还是中转机 IP，再把这条的部署日志发我，那就是别的问题。
- 本次二进制：81,902,392 字节，md5 `eb14cc340f1ff6079aa67ed536806f89`，v3.11.0。本地验证：go test（xrpanel + sub）通过、vet 通过、gofmt 干净、go build 通过。

## SOCKS5 表单改名与重排（2026-11-28 21:01，本地完成，待用户重装验证）

- 用户要求：表单里的“客户”改名为“客户端”（标签、提示、列表列名一并改）；下面四个字段按顺序重排为：第一 SOCKS5 IP（原“落地 IP（出口 IP）”）、第二账号、第三密码、第四端口（原“SOCKS5 端口”）。只改前端 `Socks5Page.tsx` 的文案与布局，字段名、校验、接口都没动。
- 本次二进制：81,902,392 字节，md5 `338ad0a11482cc61584f155b8121aff1`，v3.11.0。本地验证：tsc 通过、lint 0 警告 0 错误、前端 build 通过。

## 测试连接按钮修复（2026-11-28 20:56，本地完成，待用户重装验证）

- 真机反馈：点“测试连接”报 `连接不通：invalid character 'r' looking for beginning of value`。根因是前端 `xrSocks5Api.test`（`frontend/src/api/xrpanel.ts`）直接调 `HttpUtil.post` 且没声明 `Content-Type: application/json`，`http-init.ts` 的 `performFetch` 就默认按表单编码发送，body 是 `relayId=1&clientId=0&…`（以 `r` 开头），后端 `testSocks5` 的 `ShouldBindJSON` 解析失败。其它带 body 的请求都走 `save()`（带 JSON 头），只有这个测试接口漏了。
- 修复：`test` 调用补上 `headers: { 'Content-Type': 'application/json' }`，与 `save()` 一致。已在编好的前端包里核对：`socks5-relays/test` 调用处带 `application/json` 头。
- 本次二进制：81,902,392 字节，md5 `3c63b8f6576a54b78f25d60317e03183`，v3.11.0（仅前端改动，后端代码未变）。本地验证：tsc 通过、lint 0 警告 0 错误、前端 build 通过。

## SOCKS5 链式转发 + 测试连接（2026-11-28 下午，本地完成，未上真机）

背景：用户 2026-11-28 17:32 选了 B 方案——填的 SOCKS5 IP 就是落地 IP，出口必须是落地机 IP；并明确 SOCKS5 IP 框是自己手动填写 IP，不是选现有服务器；同时要求在一键部署下面加一个测试连接按钮。

### 1. 链式转发：落地 IP 就是填的 SOCKS5 IP

- `SocksIP` 语义改过来：必填的手动填写 IP，不再是“连接/显示地址”，也不再查服务器表。`models.go`、`service.go`、`Socks5Page.tsx` 的注释与字段说明统一写成“落地 IP（出口 IP），手动填写”。
- `DeploySocks5`（`internal/xrpanel/deploy.go`）现在只 SSH 中转机一台：先从中转机探测 `SocksIP:socksPort` 是否通，不通就明确报错、不部署（部署脚本在 `set -e` 下、探测在写单元文件之前，所以不通就是完全不部署，不会留下半个指向死目标的中转）；通了就在中转机上起 gost，监听 `socks_port`（带账号密码认证），用 `-F socks5://账号:密码@落地IP:端口` 链式转发，认证透传过去，出口就是落地机 IP。
- 如果 `SocksIP` 就是中转机自己的 IP，不走链式，直接在中转机上跑 SOCKS5（保持原有行为）。
- 校验收紧：`SocksIP` 必填且必须是合法 IP；端口不得与系统/面板端口冲突；任何一步失败都明确报错、不部署，不静默回落。
- `CancelSocks5` 只删中转机上的单元，永远不碰落地机：落地机上的 SOCKS5 从来不是面板部署的，面板也不删它。

### 2. 测试连接按钮（表单里，一键部署按钮下面）

- 后端 `POST /panel/api/xrpanel/socks5-relays/test`（`routes.go`、`service.go` 的 `TestSocks5`）：按现有路由风格，用表单值直接测，不建记录、不部署。只校验中转机、落地 IP、端口（客户/入站还没选也能点）。
- 测试从中转机上做（复用 `SystemSSHRunner`），因为流量走的是中转机那条路，不从面板本机测。
- 部署探测与测试按钮共用同一份测试逻辑（`deploy.go` 的 `socks5TestScript`，只有一份）：TCP 建连耗时（nc → python3 → bash `/dev/tcp` 三档回落）+ 有 python3 时做一次真正的 SOCKS5 握手/认证验证（greeting + 账号密码，凭据以 JSON 字面量嵌进 Python 代码，不怕密码里有特殊字符）。通了返回延迟毫秒数，不通直接报错并说清阶段：连不上/超时、还是对方不是 SOCKS5（或账号密码被拒）。
- 前端（`Socks5Page.tsx` + `api/xrpanel.ts`）：按钮点的时候置灰防重复点，结果显示在按钮附近——通了显示延迟多少毫秒（并注明握手是否验证过），不通显示报错原因。`XrSocks5Input.socksIp` 改为必填；`Socks5TestResult` 类型新增。
- 认证透传的 URL 用 `net/url` 生成（`socks5ListenURL` / `socks5ForwardURL`），账号密码做了 URL 转义，密码里有 `@`、`:`、空格也不会把 URL 拆坏。

### 本地验证（本次，全部通过）

- 新增测试 `internal/xrpanel/socks5_chain_test.go`（7 个）：链式脚本含 `-F 落地 IP/端口` 与认证透传、监听带账号密码、探测在写单元文件之前、且只发 1 次 SSH（中转机）；落地 IP 等于中转机 IP 时直连、无 `-F`/无探测；SocksIP 为空/非法时校验报错；取消脚本只含中转机单元、绝不提落地 IP；测试接口通了返回延迟 42ms 与握手 true、不通返回明确的 `not reachable` 错误、无 python3 时只报 TCP 延迟且注明握手未验证。
- `go test ./internal/xrpanel/ ./internal/sub/ -count=1`：通过；`go vet ./internal/xrpanel/ ./internal/sub/`：通过；`gofmt` 干净；`go build ./...`：通过。
- 前端 `npx tsc --noEmit` / `npm run lint`（0 警告 0 错误）/ `npm run build`（5.62s）：通过。

### 仍未验证（不得谎称已验证）

- 新二进制尚未装到 中转机 上；装上后需在真机验证：SOCKS5 选客户部署到落地机（出口 IP 确实是落地机）、测试连接按钮在真机上返回真实延迟、落地机 SOCKS5 没跑时部署明确报错且不部署、删 SOCKS5 时两端状态（中转机单元已清、落地机原有 SOCKS5 不动）、BBR 按钮、Xray+sing-box 安装按钮。

## 服务器一键装机：BBR+fq 与 Xray+sing-box（2026-11-28 凌晨，本地完成，未上真机）

背景：用户 2026-11-28 01:41 要求，新服务器不用先装 3x-ui，面板每台服务器下面给两个按钮就能把环境装好。

### 1. “一键开启 BBR+fq”（`internal/xrpanel/server_setup.go`、`routes.go`，前端 `ServersPage.tsx` + `api/xrpanel.ts`）

- 新增 `Service.EnableBBR(ctx, id)` + `POST /panel/api/xrpanel/servers/enable-bbr/:id`：走已存的 XRPanel SSH（`SystemSSHRunner`），脚本先查内核是否支持 BBR（`tcp_available_congestion_control`，不支持先 `modprobe tcp_bbr`，仍没有就明确报错退出，不碰配置）；已是 bbr 时什么都不改、返回 `alreadyEnabled`；否则把 `net.core.default_qdisc=fq` 与 `net.ipv4.tcp_congestion_control=bbr` 幂等写进 `/etc/sysctl.conf`（已有行用 sed 替换、没有才追加），`sysctl -w` 立即生效，`sysctl -p` 顺带应用文件（坏行容忍），最后再读一次 `sysctl -n` 校验——仍不是 bbr 就报错并带完整输出。脚本永不重启服务器。
- 结果存到服务器行 `XRServer.SetupStatus` / `SetupLog`（`bbr-ok` / `bbr-already` / `bbr-failed` + 完整输出），列表里“一键装机”列直接显示，点按钮后还弹结果框看完整日志。

### 2. “一键安装 Xray+sing-box”（同上文件）

- 新增 `Service.InstallCores(ctx, id)` + `POST /panel/api/xrpanel/servers/install-cores/:id`：SSH 过去装两个独立核心，不装 3x-ui、不建面板、不建 systemd 单元，只把二进制放到远程入站部署器最先找的位置。
- 版本选择（明说，不悄悄猜）：**Xray 固定 v26.10.31**，就是面板本机跑的版本（3-feature 版自带 Xray 26.10.31），远程节点与本地行为一致；**sing-box 面板里没有任何固定版本**（落地机 上从来没有），脚本在安装时用 GitHub API 取最新稳定版，API 不通时回落到 v1.11.14（最后确认过的稳定 1.11.x），解析到的 tag 以 `XR_SINGBOX_TAG=` 回显，实际装上的版本以 `sing-box version` 校验结果为准。
- 脚本步骤（每步都有标记，失败即停并报出步骤名）：`uname -m` 判架构（x86_64 → Xray `Xray-linux-64.zip` / sing-box `linux-amd64`；aarch64 → `Xray-linux-arm64-v8a.zip` / `linux-arm64`；其他架构明确报错退出）→ 缺 `curl`/`unzip`/`tar` 时用 apt-get 装（无 apt-get 则明确报错）→ 已存在可执行的二进制跳过下载（`XR_XRAY_SKIP` / `XR_SINGBOX_SKIP`，重复点按钮安全）→ 下载官方 release（Xray `XTLS/Xray-core`，sing-box `SagerNet/sing-box`）→ 解压、`install -m 0755` 到 `/usr/local/x-ui/bin/xray-linux-amd64` 与 `/usr/local/x-ui/bin/sing-box-linux-amd64`，并建 `/usr/local/x-ui/bin/xray`、`/usr/local/bin/xray`、`/usr/local/x-ui/bin/sing-box`、`/usr/local/bin/sing-box` 软链（与之前 落地机 手动修的软链一致）→ 分别跑 `xray version` / `sing-box version` 校验，任一版本为空即失败。
- 只在两个版本都校验通过才报成功；下载、解压、安装、校验任一步失败都返回确切步骤 + 完整输出，存 `cores-failed`，**部分安装永不报成功**。这是独立的显式按钮，**没有接进 Hysteria2 部署路径**：用户 2026-11-28 01:34 已明确 sing-box 自动装先不做，缺 sing-box 时 Hysteria2 部署仍像以前一样明确失败。

### 3. 前端（`ServersPage.tsx`）

- 每台服务器的操作列新增两个按钮：“一键开启 BBR+fq”、“一键安装 Xray+sing-box”，运行时禁用本行按钮（`busyId`）、未配 SSH 凭证时禁用；新增“一键装机”列显示上次状态；操作成功弹结果框（摘要：BBR 的拥塞控制/队列、核心的两个真实版本号 + 远程完整输出），失败同样弹框看报错。
- `api/xrpanel.ts` 新增 `xrServersApi.enableBBR` / `installCores`；`XrServer` 类型新增 `setupStatus` / `setupLog`。

### 本地验证（本次，全部通过）

- 新增测试 `internal/xrpanel/server_setup_test.go`（10 个）：BBR 脚本含 fq/bbr 与校验标记、不含 reboot；解析已开启/cubic 两种状态；已开启成功且存 `bbr-already`；仍 cubic 失败且存 `bbr-failed`；无凭证明确报错；安装脚本含 Xray v26.10.31 固定地址、sing-box 官方地址与 1.11.14 回落、两个安装路径与四条软链、两种架构、跳过已装与版本校验标记，且不含 3x-ui 安装；解析双版本号；双版本校验通过才成功且存 `cores-ok`；只剩一个版本时按 incomplete 失败且存 `cores-failed`；SSH 失败时错误里带出失败步骤。
- `go test ./internal/xrpanel/ ./internal/sub/ -count=1`：通过（xrpanel 1.228s，sub 79.471s）；`go vet ./internal/xrpanel/ ./internal/sub/`：通过；`gofmt` 干净；`go build ./...`：通过。
- 前端 `npx tsc --noEmit` / `npm run lint`（0 警告 0 错误）/ `npm run build`（5.44s）：通过。

### 仍未验证（不得谎称已验证）

- 新二进制尚未装到 中转机 上；装上后需在真机（最好一台全新服务器）验证：BBR 按钮在已开/未开两种状态下的表现、Xray+sing-box 按钮在 x86_64 与 aarch64 上的下载安装与版本校验、装完后直接从面板新建远程节点（不再先装 3x-ui）是否一次成功、下载失败（无网 / GitHub 不通）时是否明确报错且不报成功。
- sing-box 的最新稳定版是在安装时解析的，若 GitHub API 返回的 tag 没有对应 linux 资产，安装会明确失败——届时按报错里的 tag 检查，不应悄悄改回旧版。

## 六项改进：保留端口自动加、绑定一键更新、部署前预检、去赞助商、侧栏上移、SOCKS5 重做（2026-11-28 凌晨，本地完成，未上真机）

背景：2026-11-28 00:00–01:00 的诊断留下六项待改（见 MEMORY.md）：订阅端口 2096 要手动加保留端口才可用；绑定加端口后要取消再部署；远程下发 clients 为空导致 HK-1 有握手无数据；落地机 攒了 3 个残留单元，停错一个就断了 21858；SOCKS5 页只有中转机+端口+账号。

### 1. 新入站自动加保留端口（`internal/xrpanel/ports.go`, `service.go`, `internal/web/controller/inbound.go`）

- `ReservedPortsFor` 现在固定包含订阅端口 2096（`DefaultSubPort`），与 3500/51820/SSH 同级：整机绑定再也不会把 中转机 自己的 2096 转发到落地机——2026-11-28 00:00 订阅链接不可用的根因。
- 新增 `Service.ReserveInboundPort(serverID, port)`（幂等，只加不减）与 `SyncReservedInboundPorts(relayID)`：同步时只给三类端口加保留——本地入站（跑在面板本机上）、部署到本中转机自身的远程入站；部署到别的服务器的远程入站**不加**，它的流量必须经 DNAT 穿过中转机（HK-1 21858 经 中转机 转 落地机 就是这条路；错加会直接断节点）。
- 新增 `Service.ReserveInboundPortOnDeployedRelays(port)`：本地入站创建/改端口前先在所有已部署绑定的中转机上加保留，失败直接拦在建行之前；远程入站由 `DeployRemoteInbound` 在目标机上自动加保留（再过端口检查，所以已部署绑定的中转机自身作目标时也不会被自己的 DNAT 拦住）。
- `CheckRemoteInboundPort` 改为只拦系统端口（3500/2096/SSH/WireGuard，`IsSystemReservedPort`）：自动加上保留列表的入站端口不再被自己的检查拦住；绑定检查只在端口**不在**保留列表时才拦。
- `DeployBinding` 开头先 `SyncReservedInboundPorts`，重部署自动捡起新建入站的端口。

### 2. 绑定“更新绑定”不用取消再部署（`service.go`, `routes.go`, 前端 `RelayPage.tsx`）

- 新增 `Service.UpdateBindingDeploy(ctx, id)` + `POST /panel/api/xrpanel/relay-bindings/refresh/:id`：仅已部署的绑定可用，先重同步保留端口再重跑两步部署（部署脚本本身幂等：停旧隧道单元、重写 iptables 链），成功刷新部署时间；未部署的绑定调它会明确报错“请用部署”。
- Relay 页绑定行新增“更新绑定”按钮（仅已部署时可用），一键部署/取消部署原样保留。

### 3. 部署前预检 + known_hosts 根治 + 残留单元清理（`ssh.go`, `remote_inbound.go`, `routes.go`）

- `SystemSSHRunner` 改用面板自管的 known_hosts 文件（默认 `/etc/x-ui/xrpanel_known_hosts`，可配 `KnownHostsFile`；建不出来时回落到系统临时目录）：ssh 以 `UserKnownHostsFile` 指向它，`StrictHostKeyChecking=accept-new` 首次写入，2026-11-27 每次下发日志里的 `Failed to add the host to the list of known hosts (/root/.ssh/known_hosts)` 不再出现；`/root/.ssh/known_hosts` 从此不再被写。
- 新增 `Service.ProbeTarget(ctx, serverID, core)` + `GET /remote-inbounds/probe/:serverId[/:core]`：只读预检，返回核心二进制实际路径（xray/sing-box）、未跟踪的残留单元及警告；二进制找不到时直接报“binary not found …（查过的 4 个路径）”而不是部署到一半才失败。
- `DeployRemoteInbound` 下发前依次做：目标机自动加保留端口 → 端口检查 → ProbeTarget（核心+残留单元）→ 从面板库注入 clients（见 (a)）；任一步失败都明确报错、不写配置。
- 新增 `Service.CleanupStaleRemoteUnits(ctx, serverID)` + `POST /remote-inbounds/cleanup-stale/:serverId`：只停、删未跟踪的 `xrpanel-inbound-*` 单元及其 `/etc/xrpanel/inbounds/<id>.json` 和证书，已跟踪的已部署单元绝不碰。

### (a) 远程配置注入面板 clients（`remote_inbound.go`）——HK-1 有握手无数据的根因修复

- `BuildRemoteInboundConfig` 现在对 vmess/vless/trojan/shadowsocks 入站在 settings 里 clients 为空时直接报错（以前会下发一个 clients 为空的配置：WS/TLS 握手通过、VMess 认证无用户可匹配、网页打不开）。
- 新增 `BuildRemoteInboundConfigWithClients(ib, dbClients)`：clients 从规范化表 `clients` + `client_inbounds` 取（与本地 Xray 配置同一来源，`loadInboundClients`，只取启用客户端），与 settings 里已有的 clients 合并去重；邮箱区分大小写去重、同一身份出现两次只留一份；两个不同 UUID 共用一个邮箱直接报错（Xray 会 `User <email> already exists` 退出 23、反复重启——2026-11-28 手动修 2.json 时真实踩过）。
- Hysteria2：DB 客户端的 password/auth 在 settings 为空时补一个进 sing-box 配置。
- `DeployRemoteInbound` 改用 WithClients 版本。

### (b) 删入站先清远程单元（`remote_inbound.go`, `internal/web/controller/inbound.go`）

- `CancelRemoteInbound` 现在：目标服务器行已删时只清面板里的跟踪行（无 SSH 可连）；其余情况 SSH 删单元+配置+证书再删行。
- `delInbound` 与 `bulkDelInbounds` 都在删面板行之前先调 `CancelRemoteInbound`：取消失败时面板行保留（可重试），批量删除时失败的 id 进 Skipped、其余继续；添加入站远程下发失败回滚时也补调一次 cancel，清掉可能已写了一半的配置/单元。
- 注意：此前 CHANGELOG 称“删除入站会先取消远程部署”，代码检查发现 `delInbound`/`DelInbound` 里实际没有这个调用——本次才真正接上。

### (c) 订阅地址统一到面板域名（`relay_config.go`, `subreplace.go`, `models.go`, 前端 `RelayPage.tsx`）

- `xr_relay_config` 新增 `panelDomain`：设置后所有整机/单端口映射的展示地址都用它（例如 `relay.example.com`），不再出现 HK-1 显示中转机 IP、US-1 显示域名的混用；留空保持旧行为（各用中转机地址）；`DisplayAddressOverride` 设置时仍优先于它。
- 顺带修了一个同类 bug：`RelayConfigInput.DisplayAddressOverride` 原来是普通 string，`SetRelayConfig` 无条件覆盖——只切 `autoReplace` 开关的一次保存会把已存的手动展示地址清空；现与 `panelDomain` 一起改为 `*string`，只保存请求里实际给出的字段。
- Relay 页“订阅自动替换”卡片新增“统一展示域名”输入框（失焦保存）。

### 4. 去掉赞助商入口（前端）

- `frontend/src/routes/panelRoutes.tsx` 删 `/sponsors` 路由及 `SponsorsPage`、`CrownOutlined` 引用；`CommandPalette.tsx` 删 `/sponsors` 关键词映射。`SponsorsPage.tsx`、赞助商组件与后端 `/sponsors` 接口保留不动；登录页与仪表盘的赞助商位是另外的展示面，也保留。

### 5. 中转菜单移到 Clients 下面（前端）

- `frontend/src/layouts/AppSidebar.tsx`：`XRPanel 中转`分组改为插在 `/clients` 菜单项之后（找不到 `/clients` 时回落到末尾兜底）。“中转选项”指的是这个侧栏分组——入站表单里的“部署到的服务器”本来就在基础页靠上位置，无需移动。

### 6. SOCKS5 页重做（前端 `Socks5Page.tsx` + 后端 `models.go`、`service.go`）

- 顶行三选：中转机、客户（`GET /panel/api/clients/list`，取 email + 客户记录 id）、入站节点（`GET /panel/api/inbounds/options`）；下面两行：SOCKS5 IP + 密码、SOCKS5 端口 + 账号；一键部署仍在表单末尾。
- 后端 `XRSocks5Relay` 新增 `clientId`、`inboundId`、`socksIp` 字段并入库；创建/修改/部署时校验：两者必填且必须存在、客户必须已挂在该入站下（先查 `client_inbounds`，老入站再查 settings 里的 clients，按 UUID 或邮箱匹配）、`socksIp` 为空表示用中转机地址、填了必须是合法 IP、端口不得与系统端口/规则端口/其他 SOCKS5/面板入站/目标机远程入站冲突。
- 语义说明（用户原话“落地 IP 就是填的 SOCKS5 IP”按连接地址理解）：gost 的 SOCKS5 监听仍在中转机本机（`0.0.0.0`），出口 IP 是中转机 IP；填的 SOCKS5 IP 是客户端要连的地址（展示/连接地址），不是绑地址、也不是第二台落地机——SOCKS5 本来就没有落地机这个概念，部署后所选客户经所选中转机上线。

### 本地验证（本次，全部通过）

- 新增测试 `internal/xrpanel/improvements_test.go`（10 个）：DB clients 注入（含两个真实 UUID 进远程配置）、空 clients 报错、重复邮箱报错、同身份去重、保留端口自动加与同步（21858 不加、30176 加）、更新绑定守卫（未部署拒绝）、ProbeTarget（二进制路径 + 仅 10 号单元残留、2 号已跟踪不算残留；缺二进制明确报错）、残留清理只动 10 号单元、panelDomain 统一 + 部分保存不清空、SOCKS5 校验（必填/非法 IP/系统端口/本地入站端口冲突/未挂接客户/不存在的客户）。
- `go test ./internal/xrpanel/ ./internal/sub/ -count=1`：通过；`go vet ./internal/xrpanel/ ./internal/sub/ ./internal/web/controller/`：通过；`gofmt` 干净；`go build ./...`：通过。
- 前端 `npx tsc --noEmit` / `npm run lint` / `npm run build`：通过（SOCKS5 三项先由子代理完成并验证；本次又改了 RelayPage 与 api，重新全量验证）。
- `go build -ldflags "-w -s" -o build/x-ui main.go`：通过，产物 81,840,920 字节，md5 `d2429ddb7409546ce42a402d7c9a742b`，`./build/x-ui -v` 报 3.11.0；二进制里已确认含 `xrpanel_known_hosts`、`has no clients`、`panelDomain` 与前端“更新绑定”字样。

### 仍未验证（不得谎称已验证）

- 新二进制尚未装到 中转机 上；装上后需验证：远程入站一次下发成功且 clients 已注入（不再空）、订阅三体回刷地址统一为域名、绑定“更新绑定”端到端、新服务器预检路径、SOCKS5 选客户/入站后部署、删除远程入站时目标机单元确实被清掉。
- Hysteria2 真机连通、Docker 全流程、远程入站流量统计仍未验证。
- 已部署绑定在重部署时会先跑一次 `SyncReservedInboundPorts`：它会把面板里所有本地入站端口加进中转机保留列表（按“面板本机即中转机”的常规部署假设）；若面板本机与中转机不是同一台，这个同步是保守多加而非漏加。

## 远程部署两个真机 bug 修复（2026-11-27 深夜）

背景：3-feature 版装到 中转机 后，在面板建 HK-1（vmess，部署到 落地机）连续失败，`xr_remote_inbounds` 记录 id 7、id 8 各暴露一个 bug。下面上一节第 1 条里“xray 用 `command -v xray` 否则 `/usr/local/x-ui/bin/xray`”的描述已被本节取代。

### Bug 1 — xray 二进制找不到（id 7）

- 日志：`Failed to add the host to the list of known hosts (/root/.ssh/known_hosts).` + `ERROR: xray binary not found on this server (looked in PATH and the 3x-ui install path)`，部署 exit 1。
- 根因：部署脚本只找 `command -v xray`，否则 `/usr/local/x-ui/bin/xray`；但 3x-ui 实际安装的是 `/usr/local/x-ui/bin/xray-linux-amd64`（落地机 上 37,433,470 字节，2026-08-22），PATH 里也没有 xray，`[ -x "$BIN" ]` 检查失败。
- 修复（`internal/xrpanel/remote_inbound.go`）：BIN 解析改为 `command -v xray` → `/usr/local/x-ui/bin/xray-linux-amd64` → `/usr/local/x-ui/bin/xray` → `/usr/local/bin/xray`，逐个 `[ -x "$BIN" ]` 检查，都没有才报错退出；sing-box 同理先找 `/usr/local/x-ui/bin/sing-box-linux-amd64`，再找 `/usr/local/bin/sing-box`、`/usr/local/x-ui/bin/sing-box`。

### Bug 2 — systemd 单元 203/EXEC（id 8）

- 日志：软链修好、过了二进制检查后，`xrpanel-inbound-9.service` 建出来了，但 `Active: activating (auto-restart) (Result: exit-code)`，`ExecStart=$(command -v xray 2>/dev/null || echo /usr/local/x-ui/bin/xray) run -config /etc/xrpanel/inbounds/9.json (code=exited, status=203/EXEC)`。
- 根因：部署脚本把 `$(command -v xray …)` 这种 shell 替换直接写进了 unit 的 `ExecStart=`，systemd 不是 shell，不展开 `$(…)`，去执行字面上的 `$(command`，必然失败。
- 修复（同文件）：部署脚本先解析 BIN，`ExecStart` 改为 `$BIN run -config …`（sing-box 为 `$BIN run -c …`），unit 改用不带引号的 heredoc `<<EOF` 写出，让 `$BIN` 在部署 shell 里展开成绝对路径写进 unit。带引号的 `<<'EOF'` 会把字面 `$BIN` 写进 unit，同样起不来。

### 真机验证（手动修复，代码修复前）

- 落地机 上手动 `ln -sf /usr/local/x-ui/bin/xray-linux-amd64 /usr/local/x-ui/bin/xray`（及 `/usr/local/bin/xray`），再手动把 `xrpanel-inbound-9.service` 的 ExecStart 改成 `/usr/local/x-ui/bin/xray run -config /etc/xrpanel/inbounds/9.json`，`daemon-reload` + `restart` 后 unit 已 `active (running)`，Xray 26.6.27 启动，读取 `/etc/xrpanel/inbounds/9.json`。
- 注意：9 号入站是手动修好的，面板库里那次创建下发失败已被回滚，面板不认它；它只证明两个根因判断正确，不等于代码修复已在真机验证。

### 本地验证（本次，全部通过）

- `go test ./internal/xrpanel/ -run TestRemoteInbound -count=1`：通过；`go test ./internal/xrpanel/ -count=1`：通过（含更新后的 `TestRemoteInboundDeployScriptIdempotent`：要求脚本含 `xray-linux-amd64` 和 `ExecStart=$BIN`，且不含 `ExecStart=$(command`）。
- `go vet ./internal/xrpanel/`：通过；`gofmt` 检查改动的两个文件：干净。
- `go build ./...`：通过（中途一次链接失败是 `/tmp` 只有 512M tmpfs、`No space left on device`，改用 `GOTMPDIR=$HOME/workspace/.go-tmp` 后通过，与代码无关）。
- `go build -ldflags "-w -s" -o build/x-ui main.go`：通过，产物 81,795,864 字节，md5 `d65df1e773e74f839ba5c20ba5b83666`，`./build/x-ui -v` 报 3.11.0；二进制里已确认含 `xray-linux-amd64`、`sing-box-linux-amd64`、`$BIN run -config`，不含 `ExecStart=$(command`。
- Go 1.27.4 为本次本地构建新装（官方 tarball，`~/workspace/toolchains/go`，此前主会话里 `go` 不在 PATH）；前端未动，未重新构建。

### 仍未验证（不得谎称已验证）

- 新二进制尚未装到 中转机 上；装上后需再建一次远程节点到 落地机，验证下发一次成功、unit 起来、端口监听、客户端连通。
- 订阅替换回刷（三种体）、Hysteria2 真机连通、Docker 全流程仍未验证；`known_hosts` 那行警告（中转机 上 `/root/.ssh/known_hosts` 写不进去）是警告不是主因，未处理。

## 入站选服务器 SSH 下发 + 订阅替换真正接线 + 协议组合端口随机（2026-11-27 晚）

用户要求：入站表单里能直接选已放在 XRPanel 里的服务器并下发；订阅自动替换真正生效（节点在 XRPanel 里重建后，订阅自动把地址换成中转机，端口不变）；协议组合选的时候端口不再全是 443，要随机生成并规避已有端口。

> 背景更正：此前说的“订阅自动替换已生效”是错的——`BuildSubscriptionWithRelay()` 在全库除定义外零调用者，替换函数没接到真正下发订阅的接口上。本次把它真正接线了（见第 2 节）。

### 1. 入站可选 XRPanel 服务器并 SSH 下发

- 新表 `xr_remote_inbounds`（`internal/xrpanel/models.go`）：`inbound_id` 唯一、`server_id`、`core`（xray/sing-box）、`status`（pending/deployed/failed）、`deployedAt`、`log`（沿用绑定/规则的行记录 log 模式，可查）。
- 新文件 `internal/xrpanel/remote_inbound.go`：
  - `BuildRemoteInboundConfig()`：把面板库里的入站渲染成目标服务器上的独立核心配置。Xray 协议生成 Xray 配置（`listen` 强制 `0.0.0.0`，否则经隧道进不来）；Hysteria2 生成 sing-box 配置（`Hysteria2Config.SingBoxInbound()`）。TLS 证书在面板本机上，部署时读出、base64 嵌进脚本、写到目标机 `/etc/xrpanel/certs/` 并改写配置里的证书路径；Reality 不需要证书文件。
  - 下发脚本写 `/etc/xrpanel/inbounds/<id>.json` + systemd 单元 `xrpanel-inbound-<id>.service`（xray 用 `command -v xray` 否则 `/usr/local/x-ui/bin/xray`，sing-box 同理；找不到二进制是明确报错），`enable --now` 后校验 `systemctl is-active`，ufw 放行端口。单元是独立的，不动目标机自己的 3x-ui/Xray 配置；取消部署只删 XRPanel 自己的文件和单元。
  - `Service.DeployRemoteInbound()` / `CancelRemoteInbound()` / `CheckRemoteInboundPort()` / `RandomInboundPort()` / `RandomPresetPort()`：端口校验复用保留端口逻辑——目标机的 SSH/面板/WireGuard 端口、已部署单端口规则的监听/目标端口、SOCKS5 端口、同一目标机上其他远程入站端口都不能用；目标机是已部署整机绑定的中转机时，非保留端口会被 DNAT 转走，也直接报错。失败时行状态记 failed + 全日志，调用方回滚，不静默落到本机。
- `internal/xrpanel/routes.go`：新增 `/panel/api/xrpanel/relay-config`（get/set）和 `/panel/api/xrpanel/remote-inbounds`（list/get/deploy/cancel/randomPort/randomPresetPort）。
- `internal/database/model/model.go`：`model.Inbound` 新增 `XRTargetServerID int`（`gorm:"-"`，请求态，不落库）。
- `internal/web/service/inbound.go`：`InboundService` 新增 `SkipLocalRuntime bool`（与 `FromNodeSync` 同样的按请求复制模式），远程部署时跳过本地 Xray 推送，入站行仍保存在面板库里（订阅生成靠它）。
- `internal/web/controller/inbound.go`：`addInbound` 选了服务器时先做目标机凭据与端口预校验，把分享地址策略设为 custom、地址设为目标机地址（这样生成的链接指向真正提供服务的机器），保存后调用 `DeployRemoteInbound`；下发失败删除刚建的入站并返回错误。`delInbound` 先取消远程部署再删行，取消失败会挡住删除（不留孤儿监听）；`updateInbound` 对已部署远程入站直接拒绝（先取消部署再改，避免库与远端配置漂移）。
- 前端 `frontend/src/pages/inbounds/form/InboundFormModal.tsx`：协议组合旁边新增“部署到的服务器”下拉（仅新建），从 `GET /panel/api/xrpanel/servers/list` 拉取，默认 `面板本机（本地 Xray）`；选远程时保存的请求带 `xrTargetServerId`，并提示下发失败会回滚；保存失败时把后端错误显示出来（此前失败是静默无提示）。

### 2. 订阅自动替换真正接线

- 新表 `xr_relay_config`（`internal/xrpanel/models.go`，id 恒为 1）：`AutoReplace` 总开关（默认开）、`DisplayAddressOverride` 手动展示地址。注意：`AutoReplace` 字段**没有** `gorm:"default:true"` 标签——该标签会让 GORM 在 Create 时把显式存入的 false 又改回 true（本次测试先抓到这个问题才发现），默认值改由 `GetRelayConfig` / `LoadRelayConfig` 在无行时用代码给 true。
- 新文件 `internal/xrpanel/relay_config.go`：`LoadRelayConfig(db)` 是唯一把库里状态转成纯 `RelayConfig` 的地方——只取状态为已部署的整机绑定（地址换中转机、端口不变）和已部署且启用的单端口规则（地址换中转机、端口换成监听端口）；`GetRelayConfig` / `SetRelayConfig` 管策略行。
- `internal/xrpanel/subreplace.go`：`RelayMapping` / `Binding` 新增 `TargetPort`，`lookup` 改为端口感知——单端口映射只匹配服务端口等于 `TargetPort` 的链接，同一落地机上的其他服务不再被误改；Clash 订阅体现在会改同一代理条目的 `port:`（之前只改 `server:`，单端口规则下端口改不过来）；Base64 / Clash / sing-box 三种体复用原有逻辑。`ReplaceSubscriptionBody` 保留正文末尾换行（不保留会丢 INCY 路由行末尾的换行，`internal/sub` 的 `TestIncyRoutingIsolatedFromHappHeaders` 回归测试会失败）。
- `internal/sub/xrpanel_relay.go`：新增 `RelayConfigFromDB()`（经 `database.GetDB()` 读库，读不到时 fail-open 返回默认开）和 `ApplyRelayToBody()`（替换关掉或读不到策略时原样返回，订阅永远不断）。
- `internal/sub/controller.go`：三个真正下发订阅的入口都接线——`subs()` 的 raw/base64 体、`serveJsonBody()` 的 sing-box JSON、`serveClashBody()` 的 Clash（含 legacy）。原生成器 `GetSubs` / `GetClash` / `GetJson` 未动。
- `internal/sub/links.go`：`LinkProvider.SubLinksForSubId` / `LinksForClient` / `LinksForInbounds` 同样走替换，链接 Tab 拿到的就是真正下发的那份链接。
- 前端 `frontend/src/pages/clients/ClientFormModal.tsx`：链接 Tab 除了单端口规则，也拉取已部署整机绑定做标记——整机绑定端口不变，按“中转机地址（任意端口）”匹配；之前只按规则监听端口匹配，整机替换会被漏标。后端未就绪时仍显示未知，不伪造。
- 前端 `frontend/src/pages/xrpanel/RelayPage.tsx`：新增“订阅自动替换”卡片——总开关 + 手动展示地址输入框（失焦保存），调 `/relay-config` 接口。

规则（与之前设计一致，现已真正生效）：只有已部署（启用）的整机绑定/单端口规则才替换；地址换成中转机地址，端口默认不变，仅映射设置了 EntryPort 才改端口；`AutoReplace=false` 关掉；`DisplayAddressOverride` 非空时优先；订阅链接本身不变。

### 3. 协议组合端口随机化

- `internal/xrpanel/presets.go`：7 个组合全部加 `RandomPort: true`（此前 6 个建议 443、SS2022 建议 8388，第二个同组合入站必冲突）；`PortSuggestion` 只保留作文档/回退。`BuildOptions` 新增 `Avoid map[int]bool`；`BuildInbound` 在 `RandomPort && Port==0` 时用 `PickRandomPort(Avoid)` 从 20000–39999 抽端口，抽不到是硬错误，绝不静默回落到 443；显式 `Port` 仍优先。新增 `RandomPortForPreset(id, avoid)`。
- `internal/xrpanel/remote_inbound.go`：`Service.RandomInboundPort(serverID)` / `RandomPresetPort(presetID, serverID)`，避开集合 = 面板库已有入站端口 + 目标机保留端口（含 SSH/面板 3500/WireGuard 51820）+ 已部署单端口规则监听/目标端口 + SOCKS5 端口 + 同目标机其他远程入站端口。
- 前端 `frontend/src/lib/xray/protocol-presets.ts`：7 个组合全部加 `randomPort: true`，提示改为端口随机生成；`frontend/src/pages/inbounds/form/InboundFormModal.tsx` 的 `applyPreset` 先调服务端 `randomPresetPort` 接口（按所选目标服务器避让），服务端不可用时本地按已有入站端口随机挑；`frontend/src/api/xrpanel.ts` 新增 `xrRemoteInboundsApi.randomPort` / `randomPresetPort` 与 `xrRelayConfigApi`。
- TLS/Reality 组合仍需面板共享证书，未就绪时沿用现有 `cert_guard.go` 拦截提示，不生成看似可用的链接（未改）。

### 改动文件（本次）

后端：`internal/xrpanel/presets.go`、`internal/xrpanel/subreplace.go`、`internal/xrpanel/models.go`、`internal/xrpanel/relay_config.go`（新）、`internal/xrpanel/remote_inbound.go`（新）、`internal/xrpanel/remote_inbound_test.go`（新）、`internal/xrpanel/routes.go`、`internal/sub/xrpanel_relay.go`、`internal/sub/controller.go`、`internal/sub/links.go`、`internal/database/model/model.go`、`internal/web/service/inbound.go`、`internal/web/controller/inbound.go`。
前端：`frontend/src/lib/xray/protocol-presets.ts`、`frontend/src/api/xrpanel.ts`、`frontend/src/pages/inbounds/form/InboundFormModal.tsx`、`frontend/src/pages/clients/ClientFormModal.tsx`、`frontend/src/pages/xrpanel/RelayPage.tsx`。

### 本地验证（本次，全部通过）

- `go test ./internal/xrpanel/ -count=1`：通过（含新增测试：7 个组合全部随机端口且避让、显式端口优先、单端口映射只匹配服务端口、Clash 体只改对应条目的端口、`LoadRelayConfig` 只取已部署行且 `AutoReplace=false` 关掉、远程 Xray 配置生成与 `listen 0.0.0.0`、TLS 证书搬运后配置指向远端副本、Hysteria2 走 sing-box、部署/取消脚本内容、替换体保留末尾换行）。
- `go test ./internal/sub/ -count=1`：通过（中途修掉一个回归：替换后丢了正文末尾换行，`TestIncyRoutingIsolatedFromHappHeaders` 失败，修后通过）。
- `go vet ./internal/xrpanel/... ./internal/sub/... ./internal/web/... ./internal/database/...`：通过。
- `go build ./...`：通过；`go build -ldflags "-w -s" -o build/x-ui main.go`：通过，产物 81.8MB，`./build/x-ui -v` 报 3.11.0。
- 前端 `npx tsc --noEmit`：通过；`npm run lint`（frontend）：0 警告 0 错误（中途修掉 3 个无障碍标签问题）；`npm run build`：通过（5.65s，产物进 `internal/web/dist/`）。

### 仍未在真机验证（不得谎称已验证）

- 真机 SSH 下发远程入站（落地机/中转机 上的独立单元是否起来、端口是否监听、客户端是否连通）、真机订阅回刷（客户端拉取替换后订阅是否正常、INCY/Clash/sing-box 三种体）、Hysteria2 真机连通、Docker 全流程。
- 远程入站的流量统计不在面板本地 Xray 里，面板侧看不到这部分入站的实时流量（入站行在库里，统计需远端核心上报，暂未做）。
- 编辑已部署远程入站需先取消部署再改（有明确报错提示，未做自动重部署）。

### 部署说明（本次更新到 中转机 的方式）

不重装 3X-UI：先备份 `/etc/x-ui/x-ui.db`、`/root/cert`、旧二进制，再把新二进制传到 `/usr/local/x-ui/x-ui` 覆盖，`systemctl restart x-ui`，验证面板能打开。新表（`xr_relay_config`、`xr_remote_inbounds`）随面板启动 AutoMigrate 自动建表；旧数据不动。

## SOCKS5 改为仅中转机（2026-11-27 晚）

用户要求：SOCKS5 页里不应该再出现落地机选项，只留中转机 + SOCKS5 账号、密码、端口。第二点（A 中转给 B 后客户不用换链接走精品线路）本次**没做**。

- 模型 `XRSocks5Relay`（`xr_socks5_relays`）：彻底删掉 `landing_id` 字段，只留 `relay_id + socks_port + username + password_encrypted`。`internal/database/db.go` 新增 `dropSocks5LandingColumn()` 迁移（AutoMigrate 不删列，显式 `DropColumn`；新库无此列时直接跳过），旧库升级时该列被真正删掉，不留死字段。
- 部署 `DeploySocks5` / `CancelSocks5`：只 SSH 中转机一台。gost SOCKS5 监听跑在中转机本机（`socks5://[账号:密码@]:端口`，systemd 单元 `socks5-<id>.service` + ufw 放行），流量出口就是这台中转机的 IP；不再 SSH 第二台服务器，不再做中转机→落地机的单端口转发。取消时只清中转机上的监听单元。
- API（`Socks5Input` / `XrSocks5Relay` / `XrSocks5Input`）：删掉 `landingId`，校验只要求 `relayId`，`DeleteServer` 的引用检查里 SOCKS5 只查 `relay_id`。
- 前端 `Socks5Page.tsx`：删掉 B 落地机下拉框，只留中转机选择 + SOCKS5 端口/账号/密码；列表链路列改成只显示中转机；连接信息仍为中转机 `IP:端口:账号:******`，密码后端永不回显。
- 整机绑定与单端口规则**未动**，仍保留 `landingId`。
- 验证（本地）：`gofmt` 干净、`go vet ./internal/xrpanel/...` 通过、`go test -count=1 ./internal/xrpanel/...` 通过；前端 `npm run build` 通过（6.94s）、`npx tsc --noEmit` 通过，新 `Socks5Page` chunk 已编进 `internal/web/dist/`。`npm install` 未跑：它触发了 npmjs.org 访问确认卡片，本地 `node_modules` 已在，直接构建通过；全新干净安装时需用户先放行该确认。
- 二进制 `build/x-ui`（78M，ELF x86-64，`-v` 报 3.11.0）重建后装到 中转机（2026-11-27 晚，服务器在 Xboard/SSL 做完后又被重置过一次，见安装记录）。
- 安装记录（2026-11-27 晚）：服务器重置后是空的 Ubuntu 24.04.1（uptime 16 分钟），Xboard/Docker/Caddy/swap 全没了，`relay.example.com` 解析正常但 https/8081 均不通；无 Caddy 证书可复用。装机时新建 1G swap，装好依赖，Xray 用上游 v3.11.0 bin 资产，面板端口 3500、`webBasePath /o26PlJnqU5zDUdmuBf/`，本地 `http://127.0.0.1:3500/o26PlJnqU5zDUdmuBf/` 返回 200，数据库里 `xr_socks5_relays` 已无 `landing_id` 列。证书未完成：acme.sh 安装脚本跑完后触发执行风险检查，要求用户用 plain 话确认后才能继续用它签发，签发步骤（`--issue --standalone -d relay.example.com --server letsencrypt` + `installcert` 到 `/root/cert/relay.example.com/` + `x-ui setting -webCert/-webCertKey` + 重启）待确认后做；当前面板为 HTTP。

## 协议 / 订阅中转模块（2026-11-27；2026-11-27 晚范围更正后）

### 范围更正说明

- **每客户功能不重做**：逐项核对 3x-ui 原有功能，结果见下表；只补确实缺的字段，不推倒重做。
- **证书不重做**：3x-ui 本来就有“一个面板域名证书全节点共用”（面板绑定域名申请一次证书，所有节点共用，建节点时直接用）。本模块最初写的 `internal/xrpanel/cert.go`（`CertManager` / `EnsureCert` / `RenewCheck` / `SyncCertToServer`）已**删除**；只保留最小拦截：`internal/xrpanel/cert_guard.go`，证书未就绪时 TLS/Hysteria2 节点明确拦截并提示，不生成看似可用的链接。

### 每客户功能核对（3x-ui 原有，未动）

| 功能 | 3x-ui 原有位置 | 结论 |
|---|---|---|
| 邮箱 | `Client.Email` / `ClientRecord.Email` | 已有 |
| 流量上限 | `Client.TotalGB` | 已有 |
| IP 限制 | `Client.LimitIP` | 已有 |
| 过期 | `Client.ExpiryTime` | 已有 |
| 首次使用后开始 | 延迟启动：`ExpiryTime < 0` 即 `delayedStart`（`internal/web/service/client_renewal_preview.go`、`ClientRenewalFields.tsx` 的 `renewFirstUse`） | 已有 |
| 自动续期 | `Reset` / `ResetDay` / `ResetWeekday` / `ResetMax`、`TrafficReset` | 已有 |
| 备注 | `Client.Comment` | 已有 |
| 分组 | `Client.Group` / `ClientRecord.Group` | 已有 |
| 反向标签 | `Client.Reverse *ClientReverse{Tag}` + `InboundService.GetClientReverseTags()`（另有 `TestClientEditKeepsTheReverseTag` 等测试） | 已有；本模块一度加的 `ReverseTag` 字段是重复实现，**已删除** |
| 启用 | `Client.Enable` | 已有 |
| 重置流量 | `TrafficReset` / `TrafficResetDay` | 已有 |
| 关联入站（多选） | 无 per-client 字段；`SubBalancer.InboundIds` 属于负载均衡器，不属于客户 | **确实缺失，唯一补的字段**：`AssociatedInbounds`（逗号分隔 ID），见下 |

### 新增文件（本模块范围）

- `internal/xrpanel/presets.go` — 7 个预置协议组合，创建 inbound/客户端时下拉一选保存，自动生成 UUID/密码/端口/Reality 密钥对：
  1. `vless-reality-vision` — VLESS + Reality + Vision，Xray，端口 443，`xtls-rprx-vision`
  2. `vless-ws-tls` — VLESS + WS + TLS，Xray，端口 443，需面板共享证书
  3. `vless-xhttp-reality` — VLESS + XHTTP(mode auto) + Reality，Xray，端口 443
  4. `vmess-ws-tls` — VMess + WS + TLS，Xray，端口 443，需面板共享证书
  5. `trojan-tls` — Trojan + TLS，Xray，端口 443，需面板共享证书
  6. `shadowsocks-2022` — Shadowsocks 2022-blake3-aes-128-gcm，Xray，端口 8388
  7. `hysteria2` — Hysteria2，**sing-box 核心**（Xray 不支持 Hysteria2 服务端），UDP 443，需面板共享证书
  - `ListPresets()` / `GetPreset(id)` / `BuildInbound(presetID, opts)` 返回完整 inbound 参数模板（协议、端口建议、传输、TLS/Reality 设置）+ 首个客户端；`core` 字段注明 xray / sing-box。
- `internal/xrpanel/cert_guard.go` — 最小证书拦截（不管理证书）：
  - `CertPairReady(certFile, keyFile)`：仅校验 3x-ui 面板设置里的证书+密钥成对存在且能加载；不申请、不续期、不搬运。
  - `RequireCertForPreset(presetID, certFile, keyFile)`：TLS/Hysteria2 预置在证书未就绪时返回明确错误；Reality/SS2022 不受影响。调用方从 3x-ui 自身的 `SettingService.GetCertFile()/GetKeyFile()` 取路径传入。
  - `ErrCertNotReady`：提示先绑定面板域名并申请证书，不生成看似可用的链接。
- `internal/xrpanel/subreplace.go` — 订阅中转自动替换核心，纯函数，无 DB、无网络：
  - `ReplaceSubAddress(link, cfg)`：改写单条分享链接（vless/vmess/trojan/ss/hysteria2/tuic；vmess base64 JSON 解码改 `add` 字段再编码；ss 全 base64 形式解码改写）。
  - `ApplyRelayMapping(nodes, bindings)`：批量替换节点地址；`MappingsFromBindings` 过滤未启用绑定。
  - 规则：地址替换、**端口默认不变**（仅当映射设置 `EntryPort` 才改端口）；`RelayConfig.AutoReplace=false` 关掉自动替换；`DisplayAddressOverride` 非空时手动展示地址优先于一切映射；订阅链接本身不变。
  - `ReplaceSubscriptionBody(body, format, cfg)`：支持 Base64（解码→逐行替换→重编码）、Clash YAML（改 `server:` 值）、sing-box JSON（改 outbound `server` / `server_port`）。
  - `LinkResult{Link, Replaced, Via, OriginalAddress}`：链接页签据此返回 `replaced=true`、`via=whole-server/single-port/socks5`。
- `internal/xrpanel/hysteria.go` — Hysteria2 走 sing-box：`Hysteria2Config`（端口/密码/域名/证书路径/混淆/ALPN）、`SingBoxInbound()`、`SingBoxOutbound()`、`ShareLink()`（`hysteria2://`，SNI=面板域名，不设 insecure）、`Hysteria2FromPreset(opts, certFile, keyFile)`（证书未就绪即失败；证书路径由调用方从 3x-ui 设置传入）。
- `internal/sub/xrpanel_relay.go` — 订阅生成最小挂接（原生成器未动）：`BuildSubscriptionWithRelay(subSvc, clashSvc, jsonSvc, subId, host, format, cfg)` 先调原 `GetSubs` / `GetClash` / `GetJson`，再走替换；返回 `RelaySubscriptionResult{Body, Format, Links}`。

### 模型补字段（`internal/database/model/model.go`，只加确实缺的，不删原有字段）

- 唯一新增：`Client.AssociatedInbounds` 与 `ClientRecord.AssociatedInbounds`（`associated_inbounds` 列，逗号分隔 ID），并接通 `ToRecord()` / `ToClient()` / `MergeClientRecord()`（newer-wins），否则存取会丢字段。
- `Group` 已存在，未动；`ReverseTag` 曾误加，已删除（反向标签已有 `Client.Reverse.Tag`）。

### 验证

- `gofmt`、`go vet ./internal/xrpanel/...` 与 `go test ./internal/xrpanel/...`（本地 `~/workspace/.go` 的 Go 1.27.4，不改系统全局；构建缓存改到 `~/workspace/.go/cache`，因 `/tmp` 只有 512M tmpfs，第一轮 vet 曾因磁盘写满失败，清理后重试）：见任务回报。
- 单元测试覆盖：`ReplaceSubAddress` 多节点批量、端口不变、关掉自动替换、手动展示地址优先、vmess/ss、Base64/Clash/sing-box 三种订阅体、7 预置清单与凭证唯一性、证书未就绪拦截（空路径、不存在的文件、错配的证书/密钥对）与就绪后 Hysteria2 校验（自签名证书对）。

### 未在真机验证（不得谎称已验证）

- 预置模板生成的 inbound 未在真机 Xray/sing-box 上跑通（仅 JSON 合法性校验）。
- 真机订阅更新回刷（客户端拉取替换后订阅是否正常回刷）未验证。
- 证书拦截只在单元测试里用自签名证书对验证过逻辑，未在真机面板上点过 TLS 节点创建流程。

## 前端模块（2026-11-27）

只改 `frontend/src/` 下的文件，未动原有页面逻辑（客户弹窗只核对补缺，未重做；证书逻辑沿用原有，只加未就绪红色提示）。

### 新增页面（`frontend/src/pages/xrpanel/`）
- `ServersPage.tsx`：服务器列表（名称、IP/域名、SSH 端口、用户名、已配置/未配置、保留端口编辑、测试连接）。SSH 密码/私钥只在保存时发往后端，列表只返回 configured 标志，永不回显；编辑时留空表示不改。
- `RelayPage.tsx`：整机绑定列表（中转机/落地机下拉、状态、已部署时间、一键部署/取消部署、部署日志查看）+ 单端口规则列表（监听端口支持“换一个随机端口”，首选服务端 `GET /servers/randomPort/:id`，后端不可用时本地随机 20000–39999 并避开已有规则端口；目标端口、协议、工具、启用、状态、已部署时间、一键部署/取消部署/部署日志/编辑/删除）。
- `Socks5Page.tsx`：SOCKS5 中转（只选中转机，在中转机本机上启动 SOCKS5 服务，填 SOCKS5 端口/账号/密码，一键部署；列表显示运行状态、启动/停止/删除、连接信息 `IP:端口:账号:******`）。密码后端永不回显，连接信息密码位如实显示 `******`，部署时填的密码请自行保管。
- `NginxPage.tsx`：Nginx 反向代理条目管理（名称、域名、部署到面板本机/某服务器、监听端口、上游地址:端口、TLS 与证书状态、状态、已部署时间、一键部署/取消部署/部署日志/编辑/删除）+ 分流预览（域名 → 上游）。启用 TLS 但未填证书/密钥路径时红色提示“证书未就绪，链接不可用”，该条目部署禁用。
- `XrPanelPageShell.tsx`：四个页面的共享外壳（侧边栏 + 标题卡片 + 后端未就绪提示）。

### API 层（`frontend/src/api/xrpanel.ts`，对齐仓库内已实现的 Go 后端）
- 路由以 `internal/xrpanel/routes.go` 为准（任务初版约定的简写路径与实际实现不一致，已按实现修正）：
  - 服务器 `GET /servers/list|get/:id`，`POST /servers/add|update/:id|del/:id|test/:id`，`GET /servers/randomPort/:id`；
  - 整机绑定/单端口规则/SOCKS5/Nginx 代理均为 `GET .../list|get/:id`，`POST .../add|update/:id|del/:id|deploy/:id|cancel/:id`（取消部署叫 `cancel`，不是 `undeploy`；SOCKS5 启动/停止即 `deploy`/`cancel`；Nginx 在 `/nginx-proxies` 下，无独立 `generate` 接口，站点配置由后端部署时生成）。
- 字段名与后端 JSON 一致：服务器用 `address`（非 `host`）、`reservedPorts` 为逗号分隔字符串；绑定/规则/SOCKS5 用 `relayId`/`landingId`；SOCKS5 端口字段为 `socksPort`；`deployedAt` 为毫秒时间戳。
- 部署日志没有独立接口，日志存在行记录的 `log` 字段里，查看日志时用 `get/:id` 取最新行。
- 后端未就绪时页面显示“XRPanel 后端未就绪（待联调）”并展示空态，不用假数据冒充成功。**待联调，未真机验证。**
- 注意：后端暂无返回 `replaced` 的客户链接接口（`LinkResult` 只在 `subreplace.go` 纯函数层），链接 Tab 的替换标记见下条，用已部署规则在前端判定。

### 路由与侧边栏
- `frontend/src/routes/panelRoutes.tsx`：注册 `/xrpanel/servers`、`/xrpanel/relay`、`/xrpanel/socks5`、`/xrpanel/nginx`。
- `frontend/src/layouts/AppSidebar.tsx`：侧边栏新增“XRPanel 中转”分组，四个页面收进分组内；原有菜单不动。
- 注意：四个路由的 `titleKey` 暂用中文文案直写（缺 key 时 i18next 原样返回文案）；翻译文件 `internal/web/translation/*.json` 不在前端模块文件范围内，待后续补正式 i18n key。

### 协议组合一键选用（`frontend/src/pages/inbounds/form/InboundFormModal.tsx`）
- 新增 `frontend/src/lib/xray/protocol-presets.ts`：7 个组合——VLESS+Reality+Vision、VLESS+WS+TLS、VLESS+XHTTP+Reality、VMess+WS+TLS、Trojan+TLS、Shadowsocks 2022、Hysteria2；端口建议与后端预置一致（TLS 组合 443，SS2022 8388）。
- 入站创建/编辑表单顶部新增“协议组合”下拉（仅新建时可用，编辑时协议不可更改故禁用）：选一个自动填协议/传输/安全/端口建议，点保存即可；TLS/Reality 经原有 `onSecurityChange` 播种默认配置。
- Hysteria2 即 3x-ui 的 `hysteria` 协议（分享链接为 `hysteria2://`），组合旁注明走 sing-box，需后端 sing-box 支持。
- 证书提示（保留原有证书逻辑，只加提示）：TLS 未配置证书文件/内容、或 Reality 未配置私钥/目标站时，表单顶部红色提示“证书未就绪，链接不可用”，不生成看似可用的链接。默认播种的证书为空占位（`certificateFile: ''`），不算就绪。

### 客户编辑弹窗（`frontend/src/pages/clients/ClientFormModal.tsx`，只核对补缺，未重做）
- 核对结果：邮箱（必填）、流量上限 GB（0=不限）、IP 限制（0=不限）、过期时间、首次使用后开始开关、自动续期（续期模式）、备注、分组、反向标签（仅 VLESS 入站时显示）、关联入站多选（全选/全部清除）、启用开关、重置流量按钮、取消/保存、基本/凭据/链接三个 Tab——**3x-ui 原有均已具备，未动原有逻辑**。
- 只补了两处小说明：IP 限制下方显示“已记录 IP：n 个”；续期区上方说明“自动续期天数即续期模式里的间隔天数”。
- 链接 Tab（本次重点）：新增订阅链接（`subUri + subId`，`subUri` 由 `ClientsPage` 的 `subSettings.subURI` 传入）与各协议分享链接（原有 `/panel/api/clients/subLinks/{subId}` 接口）；分享链接地址等于某条**已部署**中转规则的中转机监听地址（中转机 `address:listenPort`）时，显示绿色标记“已替换为中转地址（经 ×× 中转）”。后端暂无带 `replaced` 的链接接口，标记为前端按已部署规则判定；XRPanel 后端未就绪、无法判定替换状态时如实显示“中转替换状态未知”，不伪造标记。
- 未做：凭据按节点独立生成——后端客户模型为单套凭据（UUID/密码/auth 共用），独立存储需后端支持，本次只保留原有凭据 Tab，未虚构按节点独立保存。

### 验证（2026-11-27）
- `npm install`（`frontend/`，node v24.22.1）：通过。
- `npx tsc --noEmit`：通过，0 错误。
- `npm run lint`（全仓 oxlint）：通过，0 警告 0 错误。
- `npm run build`：通过（`✓ built in 42.40s`），四个 XRPanel 页面均有独立 chunk（`ServersPage` / `RelayPage` / `Socks5Page` / `NginxPage` / `xrpanel`）。
- 未验证：与 XRPanel Go 后端联调（接口刚按仓库实现对齐，未实际联调）、真机部署（服务器/中转/SOCKS5/Nginx 一键部署均未在真机跑过）、Hysteria2 sing-box 实际出链、浏览器内实际点按流程。以上均未谎称已验证。

## 服务器 / 中转 / SOCKS5 / Nginx 后端模块（2026-11-27）

本节由工具链/交付模块按仓库实际文件汇总（未改业务代码，只记录所见）。

### 新增文件（`internal/xrpanel/`）
- `models.go` — 5 张表（`AllModels()` 汇总，见下）：
  - `XRServer`（`xr_servers`）：中转/落地服务器，地址、SSH 端口/用户名、密码或私钥（加密存，`AuthConfigured()` 只报已配置/未配置）、保留端口；`ToView()` 去敏感字段。
  - `XRRelayBinding`（`xr_relay_bindings`）：整机 WireGuard 绑定（中转机 + 落地机）。
  - `XRRelayRule`（`xr_relay_rules`）：单端口规则（中转监听端口 → 落地服务端口，TCP/UDP，gost/realm/socat）。
  - `XRSocks5Relay`（`xr_socks5_relays`）：SOCKS5 中转（仅中转机本机监听，无落地机）。
  - `XRNginxProxy`（`xr_nginx_proxies`）：Nginx 反代条目。
- `deploy.go` — `Deployer`：`DeployBinding` / `CancelBinding`（整机 WireGuard，
  `relayWGScript` / `landingWGScript` 生成两侧配置，预留端口不转发）、
  `DeployRule` / `CancelRule`（单端口）、`DeploySocks5` / `CancelSocks5`、
  `DeployNginxProxy` / `CancelNginxProxy`（`nginxSiteConfig` 生成站点配置）。
- `ssh.go` — `SystemSSHRunner`：调系统 `ssh` 二进制跑部署脚本（ControlMaster
  复用连接），`TestSSH` 测连通，`classifySSHFailure` 给出失败阶段与修复提示。
- `crypto.go` — `EncryptSecret` / `DecryptSecret`：SSH 密码/私钥服务端加密存储。
- `ports.go` — `ParseReservedPorts` / `FormatReservedPorts` /
  `PickRandomPort`（20000–39999，避开已用端口）/ `ReservedPortsFor`。
- `service.go` — `Service`：服务器/绑定/规则/SOCKS5/Nginx 的增删改查、
  `TestServerSSH`、`RandomListenPort` / `UsedListenPorts`（端口冲突检查）、
  各 `Deploy*` / `Cancel*` 的编排与部署日志落库。
- `routes.go` — `RegisterRoutes`，挂在 `/panel/api/xrpanel/` 下（每组均为
  `GET list|get/:id` + `POST add|update/:id|del/:id|deploy/:id|cancel/:id`）：
  - 服务器 `/servers`（另有 `POST test/:id` 测试 SSH、`GET randomPort/:id`）；
  - 整机绑定 `/bindings`、单端口规则 `/rules`、SOCKS5 `/socks5`、
    Nginx 代理 `/nginx-proxies`。
  - 部署日志无独立接口，存在行记录的 `log` 字段里，查看用 `get/:id` 取最新行。

### 接线（只改接线点，未动原有业务逻辑）
- `internal/database/db.go:97` — 迁移模型列表追加 `xrpanel.AllModels()`，
  5 张表随面板启动自动建表。
- `internal/web/web.go:289` — `xrpanel.RegisterRoutes(g, database.GetDB(), …)`，
  与面板其余接口同样走 session 登录 + CSRF（中间件在 `web.go` 里组装，
  因 `xrpanel` 不能反向 import `internal/web/session` 造成循环依赖）。

### 未在真机验证（不得谎称已验证）
- 真机 SSH 一键部署（整机绑定、单端口规则、SOCKS5、Nginx）**均未在真机验证**：
  需用户在新面板补全 SSH 信息后各点一次确认。旧面板（简易 XRPanel artifact）
  上同类部署曾验证成功，但新面板代码是重写的，不能直接沿用旧结论。
- 部署脚本在真机上的实际效果（隧道是否通、出口 IP 是否为落地、回程是否经中转、
  保留端口是否生效）未验证。

## 工具链 / 安装 / 部署文档模块（2026-11-27，本任务）

只新建/修改：`XRPanel-CHANGELOG.md`、`XRPanel-INSTALL.md`、Makefile 的 XRPanel
段落、`install.sh` 的注释、`tools/xrpanel-go-install.sh`。未动 `internal/` 与
`frontend/` 的业务代码；3x-ui 原有功能全部保留。

### 工具链
- Go：本机原先无 `go` 命令。已用官方 tarball 在 `~/workspace/.go` 本地安装
  **Go 1.27.4**（`go.mod` 钉死 `go 1.27.4`），未改系统全局、未用 sudo；
  `go version` 输出 `go version go1.27.4 linux/amd64`。一键重装脚本：
  `tools/xrpanel-go-install.sh`（已存在同版本时直接复用；下载失败时见
  `XRPanel-INSTALL.md` §5 的 Docker/有 Go 服务器替代方案）。
- Node：系统自带 Node **v24.22.1** / npm 10.9.4，低于前端要求的 Node >= 26 /
  npm >= 11（`frontend/package.json` 的 `engines`）。为验证构建，另在
  `~/workspace/.node` 本地装了 **Node v26.2.0** / npm 11.13.0（官方 tarball，
  未改系统）。日常开发请用 Node >= 26。
- C 编译器：gcc 13.3.0 已存在，CGO 可用（SQLite 驱动必需）。

### 安装 / 升级文档
- `XRPanel-INSTALL.md`：两种方式二选一写清步骤——
  - **A) install.sh 方式**：在已装 3x-ui 的服务器上先备份
    `/etc/x-ui/x-ui.db` + `/root/cert` + `/root/.acme.sh` + 旧二进制，
    再从源码编译替换 `/usr/local/x-ui/x-ui`，配置/证书不动；附回滚方法。
    注意：仓库 `install.sh` 本身仍下载**上游官方 release 包**，装本 fork
    不要直接跑它（只加了注释说明，主逻辑未改）。
  - **B) Docker 方式**：`docker compose up -d --build`，卷挂载
    `./db/` → `/etc/x-ui/`、`./cert/` → `/root/cert/`、
    `./acme/` → `/root/.acme.sh/`，数据库/证书/续期状态持久化。
  - 域名绑定与证书：**保留 3x-ui 原有逻辑，已核对**——面板域名一次申请
    （acme.sh），全节点共用一张证书；Nginx 443 反代两种做法（面板挂证书
    / Nginx 终结 TLS）；首次添加服务器只给示例（中转机 `203.0.113.10`
    SSH `22022`、落地机 `203.0.113.20`），不硬编码默认添加。
- Makefile：新增 `xrpanel-vet` / `xrpanel-test` / `xrpanel-verify`
  三个目标（只跑 `./internal/xrpanel/...`，上游目标未动）。
- `install.sh`：顶部只加 XRPanel fork 注释（指去 `XRPanel-INSTALL.md` §A，
  不要直接用它装上游包），主逻辑未改。

### 验证记录（2026-11-27，本地本机，如实记录）

| 检查项 | 结果 | 说明 |
|---|---|---|
| Go 1.27.4 本地安装 + `go version` | ✅ 通过 | `~/workspace/.go/go`，`go version go1.27.4 linux/amd64` |
| Node 26 本地安装 | ✅ 通过 | `~/workspace/.node`，v26.2.0 / npm 11.13.0（系统自带仍为 v24.22.1） |
| `go vet ./internal/xrpanel/...` | ✅ 通过 | exit 0，无输出（第二次跑；见下） |
| `go test -count=1 ./internal/xrpanel/...` | ❌ 1 项失败 | 21 个测试：**20 通过、1 失败**——`TestPresetsAllSeven`：`preset trojan-tls BuildInbound failed: xrpanel: preset trojan-tls produced invalid streamSettings JSON`（`internal/xrpanel/presets.go` 的 trojan 预置生成的 streamSettings JSON 非法；属协议模块代码问题，本任务未改业务代码，未修，需协议模块修复后重跑） |
| `npm install`（`frontend/`，Node 26） | ✅ 通过 | 612 个包，约 1 分钟；`package-lock.json` 未产生改动（`git status` 无此文件修改） |
| `npm run build`（`frontend/`，Node 26） | ✅ 通过 | 22.80s 构建成功，产物写入 `internal/web/dist/`（含 `gen:api` 步骤） |
| `go build ./...`（全仓库） | ✅ 通过 | exit 0，约 8 分钟（冷缓存编译 xray-core 等依赖；`internal/web/dist/` 已由前端构建生成，否则会报 `pattern all:dist: no matching files found`） |
| `make xrpanel-vet` | ✅ 通过 | 新增 Makefile 目标本身可用，exit 0 |
| `go vet ./...`（全仓库，第一轮） | ❌ 未完成 | `/tmp` 是 512M tmpfs，vet 编译缓存写满导致大量 `no space left on device`；已清理 `/tmp/go-build*`，后续验证改用 `GOCACHE=~/workspace/.cache/go-build` + `TMPDIR=~/workspace/.cache/tmp`（工作区磁盘 148G 可用）。全仓库 vet 未重跑——`./internal/xrpanel/...` 范围已通过 |
| `go vet ./internal/xrpanel/...`（第一轮） | ❌ 误报失败 | 当时另一并行模块正在删 `internal/xrpanel/cert.go`（范围更正），vet 中途读不到已删除的文件而报错；文件稳定后重跑通过。不是代码问题 |

补充说明：
- `npm ci` 在本仓库当前状态下**失败**（`package.json` 与 `package-lock.json`
  不同步：`Missing: minimatch@10.2.6 from lock file`），与 Node 版本无关；
  构建验证改用 `npm install` 绕过。CI 若用 `npm ci` 会同样失败，需先同步 lock。
- `internal/web/dist/` 是构建产物（gitignored），本次验证构建已生成；
  提交时不入库，部署时按 INSTALL.md 重新构建。
- 全仓库 `make verify` 未跑：它还含 `gen-check`、前后端 lint、typecheck、
  前后端全量测试、Storybook 构建与 docs 检查，超出本任务范围且耗时较长；
  需要时在有 Go/Node 26 的机器上按 `CLAUDE.md` 跑 `make verify`。

### 未在真机验证（不得谎称已验证）
- 真机 SSH 一键部署未在真机验证：需用户在新面板补 SSH 信息后点一次确认。
- 真机证书申请（acme.sh）与续期未在真机验证。
- 真机订阅更新回刷（客户端拉取替换后订阅是否正常）未验证。
- 真机 Hysteria2 节点连通性（sing-box 核心出链）未验证。
- Docker 方式整流程（`docker compose up --build` 到面板可登录）未在本机跑过
  （本机只验证了源码构建，未实际起容器）。

## 服务器 / 中转 / SOCKS5 后端模块（2026-11-27，实施者自述）

本节为中转/SOCKS5 后端实施者本人所写，以本节为准；上文“服务器 / 中转 /
SOCKS5 / Nginx 后端模块”一节为工具链模块按文件所见汇总，其中路由路径
有误（见下文“与汇总节的更正”），以本节为准。

### 范围（按 2026-11-27 晚范围更正后）

- 只做服务器/整机中转/单端口中转/SOCKS5/Nginx 反代后端。
- **每客户功能与共享证书不重做**：3x-ui 原有 `Client` 模型、证书逻辑
  均未动；本模块未改 `internal/database/model/model.go`，未改任何
  inbound/订阅/bot/API 原有逻辑。

### 新增文件（全部在 `internal/xrpanel/`，未动其他目录业务代码）

- `models.go` — 5 张表（表名前缀 `xr_`，与 3x-ui 原有表分离）：
  - `XRServer`（`xr_servers`）：`name, address, ssh_port, username,
    auth_type(password/key), password_encrypted, private_key_encrypted,
    reserved_ports`（逗号分隔）；`ToView()` / `AuthConfigured()` 只报
    已配置/未配置，API 永不返回密码或私钥明文。
  - `XRRelayBinding`（`xr_relay_bindings`）：整机绑定，`relay_id,
    landing_id, wg_port(默认 51820), tunnel_subnet(默认 10.99.0.0/24),
    status, deployed_at, log`；另存 WireGuard 密钥对（公钥明文、私钥
    加密，见 `deploy.go`）。
  - `XRRelayRule`（`xr_relay_rules`）：单端口规则，`relay_id, landing_id,
    listen_port, target_port, protocol(tcp/udp/tcp+udp), tool
    (gost/realm/socat/iptables), enabled, status, deployed_at, log`。
  - `XRSocks5Relay`（`xr_socks5_relays`）：`relay_id, landing_id,
    socks_port, username, password_encrypted, status, deployed_at, log`。
  - `XRNginxProxy`（`xr_nginx_proxies`）：`server_id(0=面板本机),
    name, domain, listen_port, upstream_address, upstream_port,
    enable_tls, cert_path, key_path, status, deployed_at, log`。
  - `AllModels()` 供 `db.go` 做 AutoMigrate。
- `crypto.go` — `EncryptSecret` / `DecryptSecret`（AES-256-GCM，随机
  nonce）：密钥来源依次为环境变量 `XUI_XRPANEL_CRED_KEY`（base64 32 字
  节）、密钥文件 `XUI_XRPANEL_CRED_KEY_FILE`（默认
  `/etc/x-ui/xrpanel_cred_key`，首次使用自动生成 0600）、最后为内存
  临时密钥（不可持久化，会打日志警告，不静默降级）。
- `ssh.go` — `SystemSSHRunner`（调系统 `ssh` 二进制）：
  - `ssh -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10`；
    ControlMaster 复用（`ControlPath` 在 /tmp，`ControlPersist=60s`）。
  - 密码认证走 `SSH_ASKPASS` + 临时 helper 脚本（密码只放进程环境，
    不上命令行）；密钥认证走临时 0600 密钥文件；两种临时文件用完即删。
  - 失败返回 `*SSHDialError`：含阶段（connect/auth/exec）、面板出口
    IP（UDP dial 目标地址得出，不发包）、修复方向（如“服务器只接受
    密码而面板在用密钥”“检查 ufw/安全组放行面板出口 IP”等）。
- `ports.go` — 纯函数：`ParseReservedPorts` / `FormatReservedPorts`
  （逗号分隔、去重排序、丢弃非法值）；`PickRandomPort`（随机端口
  20000–39999，避开已用规则端口、保留端口、SSH 端口、WireGuard 端口、
  面板端口 3500）；`BuildAvoidSet` / `IsPortFree` / `ReservedPortsFor`。
- `subscription.go` — 纯函数 `ReplaceSubscriptionAddress(link, newAddr)`：
  改写单条分享链接的地址、端口保持不变（vless/trojan/hysteria2/ss/
  tuic 等 URI 直接换 host；vmess 解 base64 JSON 改 `add` 字段再编码；
  解析失败或未知协议原样返回）；`ReplaceSubscriptionAddresses` 批量版。
  注意：订阅体层面的批量替换（Base64/Clash/sing-box）由另一模块的
  `subreplace.go` 负责，本函数只做单链接地址替换。
- `deploy.go` — `Deployer`（`SSH SSHRunner` 接口，可注入假实现测试）：
  - 整机 WireGuard 两步部署（每步一次 SSH 调用，避开 30 秒请求超时）：
    面板用 X25519 生成两侧密钥对（私钥加密存库、复用，不每次重生）；
    relay 侧 `xrpanel0` 拿 `10.99.0.1/32`、`ListenPort 51820`，落地侧
    `10.99.0.2/32`；部署前幂等清理（先删旧接口、table 200 规则/路由、
    iptables 残留再加；PostUp 命令全部加 `|| true`，`wg-quick` 在
    `set -e` 下不因一条清理命令失败而整体 abort——这是旧面板落地部署
    曾失败的真实原因）；已装 WireGuard 时跳过安装；DNAT 用专用 nat
    链 `XR-RELAY`：保留端口（SSH、WireGuard、单端口规则端口、面板端口
    3500 及服务器配置的保留端口）先 RETURN，其余全端口 DNAT 到
    `10.99.0.2`；落地只做回程策略路由（table 200 + connmark），不改
    默认路由；落地部署后等握手（最多约 10 秒）再报成功。
  - 取消整机部署先恢复落地出口（删 table 200 / mangle 残留、down 隧道），
    再清中转侧 DNAT 链与隧道。
  - 单端口部署：gost 2.11.5 / realm 2.6.3（按 `uname -m` 选 amd64/arm64
    包，自动下载安装，失败报明确错误）、socat 走包管理器；iptables
    DNAT（TCP 快路径；tool=iptables 时 TCP+UDP 都走 DNAT）+ ufw allow；
    systemd 单元 `portfwd-<id>.service`；部署后校验 `systemctl is-active`。
    分层说明：iptables DNAT 负责 TCP，gost/realm/socat 服务负责 UDP
    中转（tool=iptables 时无用户态进程）。
  - SOCKS5：gost SOCKS5 监听部署在中转机本机（出口即中转机）；取消时只清中转机。
  - Nginx：生成 `/etc/nginx/sites-available/xrpanel-<id>.conf` 并
    `nginx -t` 后 reload；`server_id=0` 时在面板本机本地执行，否则走 SSH。
- `service.go` — `Service`（构造时传入 `*gorm.DB`，本包不 import
  `internal/database`，避免与 `db.go` 循环 import）：五类资源的
  CRUD + `TestServerSSH` + `RandomListenPort` / `UsedListenPorts`（建
  规则时做端口冲突检查，`randomListenPort=true` 时服务端随机选端口）+
  各 `Deploy*` / `Cancel*`：成功标 `deployed` + `deployedAt`，失败标
  `failed` 并把完整日志存进 `log` 字段（截断到 64KB）；已部署的
  记录改端口/工具或删除前必须先取消部署；禁用规则部署前必须先启用。
- `routes.go` — `RegisterRoutes(g, db, middlewares...)`，认证中间件由
  `web.go` 传入（本包不能 import `internal/web/session`，否则经
  `internal/database` 形成 import cycle）。

### 路由（权威列表，前端以此为准；与汇总节的更正）

基路径 `<basePath>/panel/api/xrpanel`，每组均为 `GET list`、`GET get/:id`、
`POST add`、`POST update/:id`、`POST del/:id`、`POST deploy/:id`、
`POST cancel/:id`；响应均为 `{success, msg, obj}`（`internal/web/entity.Msg`）：

- 服务器 `/servers`，另有 `POST test/:id`（SSH 连通测试）、
  `GET randomPort/:id`（换一个随机端口）。
- 整机绑定 **`/relay-bindings`**（不是汇总节写的 `/bindings`）。
- 单端口规则 **`/relay-rules`**（不是汇总节写的 `/rules`）。
- SOCKS5 **`/socks5-relays`**（不是汇总节写的 `/socks5`）。
- Nginx 代理 `/nginx-proxies`。
- 部署日志无独立接口，存在行记录的 `log` 字段里，用 `get/:id` 取最新行。

### 最小挂接（只改这两处，未重写文件）

- `internal/database/db.go`：`allModels()` 末尾追加
  `xrpanel.AllModels()...`，5 张表随面板启动 AutoMigrate。
- `internal/web/web.go:289`：`initRouter` 里
  `xrpanel.RegisterRoutes(g, database.GetDB(), xrpanelLogin,
  middleware.CSRFMiddleware(...))`，与面板其余接口同样走 session
  登录 + CSRF；`xrpanelLogin` 未登录时 AJAX 返回 401 JSON、否则重定向
  到登录页（与 `controller.BaseController.checkLogin` 同行为）。

### 示例服务器（只写文档，不硬编码）

- 中转 `中转机`：`203.0.113.10`，SSH 端口 `22022`，CN2 GIA，洛杉矶。
- 落地 `落地机`：`203.0.113.20`，香港，普通线路。
- 以上两台**未**预置进数据库、不作为默认已添加；用户需在新面板手动
  添加服务器并补 SSH 信息。

### 验证（2026-11-27，本地 `~/workspace/.go` 的 Go 1.27.4，不改系统全局）

- `gofmt`：本模块文件与 `db.go`、`web.go` 均已格式化，无输出。
- `go vet ./internal/xrpanel/...`：通过（exit 0）。第一轮曾因另一并行
  模块正在删 `internal/xrpanel/cert.go` 而误报“文件不存在”，文件稳定
  后重跑通过，不是代码问题。
- `go vet ./internal/database/...`：通过（exit 0）。
- `go vet ./internal/web/`：通过（exit 0）。
- `go test ./internal/xrpanel/...`：本模块的 11 个测试全部通过
  （`TestParseReservedPorts`、`TestFormatReservedPorts`、
  `TestBuildAvoidSetAndIsPortFree`、`TestPickRandomPortAvoids`、
  `TestReservedPortsFor`、`TestEncryptSecretRoundTrip` 随机 nonce、
  `TestReplaceSubscriptionAddressVless`（端口保持 33377）、
  `TestReplaceSubscriptionAddressTrojanAndHysteria2`（端口保持 59596）、
  `TestReplaceSubscriptionAddressVmess`、
  `TestReplaceSubscriptionAddressLeavesBadLinksAlone`、
  `TestReplaceSubscriptionAddresses`）。
  全包跑时另有 1 项失败：`TestPresetsAllSeven`（`trojan-tls` 预置
  `streamSettings` JSON 非法），属协议预置模块（`presets.go`）的代码
  问题，不在本模块范围，未修。

### 未在真机验证（不得谎称已验证）

- **真机 SSH 一键部署未在真机验证**：整机绑定、单端口规则、SOCKS5、
  Nginx 均未在真机跑过。需用户在新面板补全 SSH 信息后各点一次确认。
  旧面板（简易 XRPanel artifact）上同类部署曾验证成功，但新面板代码
  是重写的，不能直接沿用旧结论。
- 部署脚本在真机上的实际效果（隧道是否通、出口 IP 是否为落地、
  回程是否经中转、保留端口 3500 是否生效）未验证。
- gost/realm 自动下载安装未在真机跑过（只核对了 release 包名：
  gost 2.11.5 `gost-linux-amd64-2.11.5.gz`、realm 2.6.3
  `realm-x86_64-unknown-linux-gnu.tar.gz`）。
- 与前端联调未做（前端页面按本节路由对齐，待联调）。
