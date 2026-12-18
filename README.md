# XRPanel 安装包仓库

这是 XRPanel 的**公开安装包仓库**：只放编译好的安装包（Releases）、安装/更新脚本和更新日志。源码不在此仓库。

安装包是全新空面板，不含任何个人数据；安装时随机生成管理员用户名、密码和访问路径。

## 一键安装

```bash
bash <(curl -Ls https://raw.githubusercontent.com/weeeeili/CX-3XUI-Releases/main/install.sh)
```

安装指定版本，在命令后加版本标签（例如 `v3.11.22-xrpanel`）：

```bash
bash <(curl -Ls https://raw.githubusercontent.com/weeeeili/CX-3XUI-Releases/main/install.sh) v3.11.22-xrpanel
```

## 说明

- 每个安装包旁附 `.sha256` 校验和，`install.sh` 与面板更新都会校验，不匹配即中止。
- 安装完成后运行 `x-ui` 打开管理菜单（启停服务、查看/重置登录凭据、管理 SSL 证书等）。
- 更新日志见 [XRPanel-CHANGELOG.md](XRPanel-CHANGELOG.md)。
- XRPanel 基于开源项目 3x-ui（GPL-3.0）。
