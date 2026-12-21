# ZanGIT

基于 **Zan** 原生构建的跨平台高性能 Git 核心引擎与商业级多仓库桌面工作台（`ZanGIT` GUI + `zangit-cli`）。

核心能力：
- **多仓库批量管理中心（Batch Hub）**：支持目录递归批量发现仓库（如 `zan-packages-split` 等百仓工作区）、按名称/分支过滤与「仅脏库」筛选、自由勾选（全选/选脏库/清空），一键对选定仓库执行 **批量体检、批量 Fetch、批量 Pull、批量 Push、批量暂存提交、批量切分支、批量清理 `.git/*.lock` 残留锁**，并在底部实时汇总每个仓库的成功/跳过/失败报告。
- **对照 SourceGit 补齐完整日常工作流**：
  - **提交历史**：DAG 提交图谱、按提交/作者/SHA 检索、Soft/Mixed/Hard Reset、Cherry-Pick、Revert、基于任意提交建分支/建标签、Myers 行级彩色 Diff。
  - **工作区变更**：暂存/取消暂存（单文件与全部）、丢弃修改（单文件与全部）、Conventional Commits 一键前缀、Amend、提交并推送。
  - **分支/标签/远端**：本地与远端分支检出（自动建本地跟踪分支）、新建/删除分支、Merge、Rebase、新建/删除标签、纯 Zan 解析 `.git/config` 查看远端。
  - **储藏（Stash）**：新建储藏（支持含未跟踪文件与自定义备注）、Apply、Pop、Drop、Clear 及点选实时查看 Stash Diff。
  - **提交详情双栏与代码追溯（对标 SourceGit）**：底部升级为左「变更文件列表（`A/M/D` + 增删行统计）」+ 右「Diff / 详情检视器」双栏；支持点选单文件过滤 Diff、纯 Zan 零子进程**单文件历史追溯（File History）**、逐行 **Blame**、纯 Zan 解析 **Worktrees（多工作树）** 与 **Submodules（`.gitmodules`）**、纯 Zan **贡献者提交统计**、内置**操作日志（Command Log）**、纯 Zan **提交补丁导出（`.patch`）** 以及一键**在系统终端打开**。
  - **仓库生命周期与系统集成**：初始化新仓库（Init）、克隆远端仓库（Clone）、系统文件管理器打开（Reveal in Finder）、终端打开（Open in Terminal）。
- **消灭 AI 时代的 Git 进程与磁盘风暴**：本地读写 100% 纯 Zan 单进程执行，配合 `.git/index`（mtime/size）与 `HEAD Tree` 缓存，杜绝 `git-gc` / `git-repack` / `git-fsmonitor--daemon` 拖满 CPU 与硬盘；内置「AI 哨兵」扫描宿主机 `git*` 进程与残留锁文件。
- **原生皮肤系统**：通过 `ThemeSettings.Enable(app)` 直接集成 Zan 标题栏原生皮肤切换器，界面全面使用 `var(--*)` 皮肤 Token 与原生虚拟化 `ListView<T>` 行控件，工作区与皮肤偏好持久化于 `~/.zangit/workspace.json`。

## 编译与运行

```bash
# 编译 CLI 与 GUI
bash scripts/build.sh all

# 启动多仓库桌面 GUI（自动加载 ~/.zangit/workspace.json）
./build/ZanGIT /path/to/your/repo

# CLI 与批量管理示例
./build/zangit-cli -C /path/to/repo status
./build/zangit-cli -C /path/to/repo log -n 30
./build/zangit-cli -C /path/to/repo stash list
./build/zangit-cli -C /path/to/repo reset --mixed HEAD
./build/zangit-cli batch /path/to/workspace status
./build/zangit-cli batch /path/to/workspace clean-locks
./build/zangit-cli batch /path/to/workspace commit "chore: batch sync"
./build/zangit-cli -C /path/to/repo bench
```

## 验证

```bash
bash tests/verify_parity.sh
```
