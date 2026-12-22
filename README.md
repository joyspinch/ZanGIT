# ZanGIT

基于 **Zan** 原生构建的跨平台（Windows / macOS / Linux）高性能 Git 核心引擎与商业级多仓库桌面工作台（`ZanGIT` GUI + `zangit-cli`）。

核心能力：
- **精简 `DataTable` 仓库列表 + SourceGit 多标签工作台**：
  - 顶部采用文档多标签栏：首标签常驻独立 **`仓库列表 (N)`**，每个打开的仓库作为独立标签页（`[● RepoName ×]`），标签热区与底部分隔线完全贴合零死区，自动记忆上次打开的标签会话、折叠状态与草稿提交信息。
  - **`Zan.Gui.DataTable` (`DataGrid<RepoSummary>`) 仓库总表**：原生支持复选框多选与表头全选、左侧冻结 `仓库名称` 列（`●` 标识已开标签页，双击任意行直接打开/切换标签页）、纯净彩色 `状态` 标签列（`干净` / `有修改` / `已暂存` / `锁阻塞`，不重复 `变更数` 数字）与条件高亮 `变更数` 数值列、列头点击排序、可展开 **按列筛选行（`列筛选`）**；去除电子表格单元格选框、右下角填充柄、冗余汇总栏与电子表格内置右键项，点击普通单元格不会意外清空已勾选仓库。
  - **单仓 / 批量两态收敛右键菜单与多仓流式执行**：右键菜单按当前勾选仓库数自动切换——勾选 `>= 2` 个仓库时仅展示可批量执行的动作（批量 Pull / Push / Fetch / 暂存并提交 / 切换分支 / 贮藏 / 清理 `.lock` / 取消勾选 / 批量移除），屏蔽无法批量的单仓项；`<= 1` 个时展示精简 8 项单仓操作。所有批量任务单队列串行执行防 CPU/SSH 风暴并实时输出台账。
- **纯 Zan 五分页配置中心（零子进程读写 `.git/config` / `~/.gitconfig` / `.gitignore` + 自定义文件状态配色）**：
  - 内置五分页配置中心（快捷键 `Cmd/Ctrl+,` 或工具栏「配置」）：
    1. **仓库配置（`.git/config`）**：仓库独立身份 `user.name` / `user.email`（留空自动继承全局）、当前分支上游 `branch.<name>.remote` 与 `merge`、拉取策略 `pull.rebase`、跨平台换行符 `core.autocrlf`、`fetch.prune`、中文路径直显 `core.quotepath`、`core.filemode` 与仓库级 `http.proxy`。
    2. **远端管理（Remotes CRUD）**：纯 Zan 零子进程新增、修改 URL、重命名（同步更新分支上游、`refs/remotes/*` 与 `packed-refs`）、删除远端及单远端定向抓取/推送；左侧引用树右键 `origin` 节点即可直接操作。
    3. **忽略规则（`.gitignore`）**：多行实时编辑与跨平台编译产物 / 系统元数据 / IDE 预设一键追加；未暂存树右键任意文件或目录可直接按路径或 `*.ext` 后缀加入 `.gitignore`。
    4. **全局配置（`~/.gitconfig` / Linux XDG `~/.config/git/config`）**：全局身份、`init.defaultBranch`、`pull.rebase`、`core.autocrlf`、`core.quotepath` 与全局代理。
    5. **状态颜色（自定义配色与持久化）**：为修改 `[M]`、新增 `[A]`、删除 `[D]`、未跟踪 `[?]`、重命名 `[R]`、冲突 `[U]` 六种文件状态提供原生 `ColorPicker` 调色盘、HEX 输入、实时预览与一键恢复默认配色，持久化至 `~/.zangit/workspace.json`，同步驱动未暂存树、已暂存树、历史提交变更树与仓库总表状态标签配色，且保持万级文件 `TreeView` 零子控件虚拟化。
- **极简三栏单仓工作台 + 万级变更文件零卡顿虚拟化**：
  - **未暂存 / 已暂存上下分栏树**：极简顶栏（居中核心动作 `抓取 / 拉取 / 推送 / 贮藏 / 新分支`）+ 左侧导航树（`历史记录 / 本地更改 / 贮藏列表` + `本地分支 / 远程列表 / 标签列表 / 子模块列表 / 工作树列表`）+ 中间上下拆分的 **`未暂存 (N)`** 与 **`已暂存 (N)`** 面板 + 右侧双行号 Myers Diff 与多行 `TextArea` 提交框。
  - **树形目录 ↔ 平铺列表一键切换与万级文件零子控件开销**：通过 $O(N)$ 单趟前缀差分算法（`GitFileTreeBuilder`）驱动原生非模板化 `TreeView`（视口直绘，**0 子 `Control` 实例分配**）及单次 `.git/index` 事务批量暂存（`StagePaths` / `UnstagePaths`）。实测 10,000 文件仓库 / 5,000 并发修改下，整窗 DOM 控件数恒定，Pure-Zan `status` 耗时 ~104ms（快于官方 `git status` 的 ~193ms）。
  - **纯 Zan 代码块级暂存/退回/丢弃（Hunk Patcher）、重命名 `[R]` 配对与合并冲突 `[U]` 一键解决**：
    - **代码块级精准操作**：`GitHunkPatcher` 纯内存解析并正/反向应用任意 `@@ -old +new @@` 差异块（严格保留 CRLF/LF 与末尾换行，零外部 `git apply` 子进程），支持在 Diff 视图顶部点击 `暂存块 #N` / `退回块 #N` / `丢弃块 #N`，或在任意 Diff 行右键按块暂存、退回、丢弃及复制标准 Hunk Patch。
    - **重命名 `[R]` 检测与原子退回**：`GetStatus` 与 `DiffTrees` 支持两阶段纯 Zan 重命名检测（$O(1)$ OID 精确配对 + `>= 50%` 行相似度配对），树形与列表视图直观显示 `[R] newPath <- oldPath` / `oldPath -> newPath`；取消暂存重命名文件时原子恢复 HEAD 旧路径索引并移除新路径索引。
    - **合并冲突 `[U]` 高亮、一键解决与多父节点合并提交**：解析 `.git/index` stage `1/2/3` 未合并条目（仅归入「未暂存」并自动聚焦预览 `<<<<<<<` / `=======` / `>>>>>>>` 冲突块，拦截含残留冲突标记文件的误双击暂存），支持右键一键采用当前分支（`--ours`）、传入分支（`--theirs`）或标记已解决；自动读取 `.git/MERGE_MSG` 预填提交框，并在 `Commit` 时原生写入 `.git/MERGE_HEAD` 多父节点合并提交及本地时区偏移。
    - **高频交互体验打磨**：勾选「修补（Amend）」自动载入 `HEAD` 完整提交说明、空提交防误拦、`Cmd/Ctrl+Enter` 快捷提交、历史视图 `全部引用 / 当前分支` 图谱范围切换与分段 `更多` 加载、中文相对时间、游离 `HEAD` 检出任意历史提交/标签，以及全视图一键复制 SHA / 提交说明 / 相对路径 / 完整路径 / Diff。
  - **脏工作区安全切分支与完整高阶工作流**：`CheckoutBranch` 与 `CheckoutCommitDetached` 内置未提交修改冲突门禁（目标提交存在差异时阻止覆盖本地修改，无冲突修改安全随切带过）；支持 DAG 提交图谱、单文件 Diff 过滤、Soft/Mixed/Hard Reset、Cherry-Pick、Revert、Merge、Rebase、Stash、纯 Zan 单文件历史追溯（File History）、逐行 Blame、Worktrees / Submodules 双击新标签打开与更新、贡献者统计及 `.patch` 补丁导出。
- **全平台原生适配（Windows / macOS / Linux）与 AI 时代防风暴哨兵**：
  - `GitPlatform` 统一封装三端路径规范化（Windows 盘符根 `C:\` 保护、`/`↔`\` 原生转换、`~` 与 `USERPROFILE` / `XDG_CONFIG_HOME`）、初始化平台默认项（Windows 自动写入 `filemode=false` / `symlinks=false` / `ignorecase=true`）、非阻塞打开系统文件管理器（访达 / 资源管理器 / 文件管理）与系统终端（Terminal / Windows Terminal & PowerShell / Linux 桌面终端探测），以及跨平台 `git*` 进程扫描（Windows `tasklist` CSV + POSIX `ps`）。
  - 远端同步与批量操作强制注入 `-c gc.auto=0 -c maintenance.auto=0` 并串行队列化，首次推送无上游分支自动补 `-u <remote> <branch>`；通过 `ThemeSettings.Enable(app)` 直接复用 Zan 标题栏原生皮肤切换器。

## 编译与运行

```bash
# 编译 CLI 与 GUI
bash scripts/build.sh all

# 启动多仓库桌面 GUI（自动加载 ~/.zangit/workspace.json 与上次打开的仓库标签页）
./build/ZanGIT /path/to/your/repo

# CLI 配置、代码块操作、冲突解决与批量管理示例
./build/zangit-cli -C /path/to/repo status
./build/zangit-cli -C /path/to/repo stage-hunk src/main.zan 1
./build/zangit-cli -C /path/to/repo unstage-hunk src/main.zan 1
./build/zangit-cli -C /path/to/repo discard-hunk src/main.zan 1
./build/zangit-cli -C /path/to/repo resolve --theirs src/conflict.zan
./build/zangit-cli -C /path/to/repo checkout --detach v1.0.0
./build/zangit-cli -C /path/to/repo config --list
./build/zangit-cli -C /path/to/repo remote -v
./build/zangit-cli -C /path/to/repo ignore add "build/"
./build/zangit-cli batch /path/to/workspace status
./build/zangit-cli batch /path/to/workspace clean-locks
./build/zangit-cli -C /path/to/repo bench
```

## 验证

```bash
bash tests/verify_parity.sh
```
