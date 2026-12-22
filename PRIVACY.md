# ZanGIT 隐私与数据处理政策（Privacy Policy）

**生效日期**：2026-12-22

ZanGIT 遵循**源代码 100% 本地处理、远端凭据钥匙串加密、零代码遥测**的隐私安全原则。

## 1. 本地仓库直读架构
- 本软件内置纯 Zan 实现的 `.git` 对象库、Packfile v2 与索引解析引擎，所有源代码差异比对、历史检索与暂存操作完全在您的本机完成，绝不会将您的任何源代码片段、提交说明、分支名或仓库路径上传至许可方服务器。

## 2. Git 凭据与令牌加密存储（`Zan.Keychain`）
- 远端仓库 HTTPS 个人访问令牌（PAT）、账号凭据与商业授权会话统一通过 `Zan.Keychain` 存入操作系统原生钥匙串（macOS Keychain / Windows Credential Manager）或设备绑定的 AES-256-GCM 认证加密保险库，工作区配置文件绝不落盘明文 Token 或密码。

## 3. 崩溃诊断与脱敏（默认关闭）
- **默认关闭**：`telemetryOptIn` 默认设为 `false`。异常崩溃时，`GitDiagnosticsService` / `CrashGuard`（`Zan.Diagnostics`）仅在本地应用数据目录 `crashes/` 下生成结构化崩溃日志，不会自动上报。
- **PII 自动遮蔽**：诊断摘要在写入磁盘前自动遮蔽本机用户路径、提交者邮箱地址、远端 URL 内嵌凭据以及 Bearer / PAT 令牌。

## 4. 自动更新与用户控制权
- 自动更新（`Zan.AppUpdate`）仅通过 HTTPS 获取经 RSA 签名与 SHA-256 哈希核验的更新包清单。您可随时在凭据管理弹窗中清除已保存的钥匙串令牌或卸载并移除本地配置目录。
