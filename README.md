# ZanGIT

基于 **Zan** 原生构建的跨平台高性能 Git 核心引擎与商业级多仓库桌面工作台（`ZanGIT` GUI + `zangit-cli`）。

核心能力：
- **多标签架构 + 独立「仓库列表」批量中心（对标 SourceGit）**：
  - 顶部采用文档多标签栏：首标签常驻独立 **`仓库列表 (N)`**，每个打开的仓库作为独立标签页（`[● RepoName ×]`）并自动记忆上次打开的标签会话与各自的筛选/草稿提交信息。
  - **多仓库批量操作**：在「仓库列表」标签页支持目录递归扫描发现仓库、按名称/分支/路径搜索或粘贴本地路径回车直接开仓、自由勾选（全选 / 选脏库 / 仅脏库），一键串行执行 **批量更新（Pull）、批量推送（Push）、批量抓取（Fetch）、批量暂存提交、批量切分支、批量体检、批量清理 `.git/*.lock` 残留锁**，自动跳过无远端或锁阻塞仓库并在底部实时滚动输出台账。
- **极简三栏单仓工作台 + 万级变更文件零卡顿虚拟化**：
  - **未暂存 / 已暂存上下分栏树**：严格对齐 SourceGit 的极简顶栏（居中核心动作 `抓取 / 拉取 / 推送 / 贮藏 / 新分支`）+ 左侧导航树（`历史记录 / 本地更改 / 贮藏列表` + `本地分支 / 远程列表 / 标签列表 / 子模块列表 / 工作树列表`）+ 中间上下拆分的 **`未暂存 (N)`** 与 **`已暂存 (N)`** 面板 + 右侧双行号 Myers Diff 与多行 `TextArea` 提交框。
  - **树形目录 ↔ 平铺列表一键切换与万级文件零子控件开销**：通过 $O(N)$ 单趟前缀差分算法（`GitFileTreeBuilder`）构建目录树或平铺列表，驱动原生非模板化 `TreeView`（`tpl == null` 视口直绘，**0 子 `Control` 实例分配**，折叠子树 $O(1)$ 跳过）及单次 `.git/index` 事务批量暂存（`StagePaths` / `UnstagePaths`）。实测 10,000 文件仓库 / 5,000 并发修改下，整窗 DOM 恒定 248 个控件，Pure-Zan `status` 耗时 ~104ms（快于官方 `git status` 的 ~193ms），实时输入过滤与整目录双击暂存毫秒级响应。
  - **完整日常与高阶工作流**：DAG 提交图谱、提交变更文件树与单文件 Diff 过滤、Soft/Mixed/Hard Reset、Cherry-Pick、Revert、Merge、Rebase、Stash（新建/Apply/Pop/Drop/Clear/Diff）、纯 Zan 零子进程**单文件历史追溯（File History）**、逐行 **Blame**、Worktrees / Submodules 检视、贡献者统计、补丁导出（`.patch`）及操作日志。
- **消灭 AI 时代的 Git 进程与磁盘风暴**：本地读写 100% 纯 Zan 单进程执行，远端同步与批量操作强制注入 `-c gc.auto=0 -c maintenance.auto=0` 并串行队列化，杜绝 `git-gc` / `git-repack` / `git-fsmonitor--daemon` 拖满 CPU 与硬盘；内置「哨兵」实时体检宿主机 `git*` 进程与残留锁文件。
- **路径规范化自愈与原生皮肤系统**：内置 `GitRepository.NormalizeUserPath`（兼容 `~/` 展开、引号剥离、末尾斜杠剥离及 `.git` 目录定位）并在加载 `~/.zangit/workspace.json` 时自动剔除无效历史脏路径；通过 `ThemeSettings.Enable(app)` 直接复用 Zan 标题栏原生皮肤切换器，全界面采用 `var(--*)` 皮肤令牌适配深浅色主题。

## 编译与运行

```bash
# 编译 CLI 与 GUI
bash scripts/build.sh all

# 启动多仓库桌面 GUI（自动加载 ~/.zangit/workspace.json 与上次打开的仓库标签页）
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
