# ZanGIT

基于 **Zan** 原生构建的跨平台高性能 Git 核心引擎与多仓库桌面工作台（`ZanGIT` GUI + `zangit-cli`）。

核心目标：
- **消灭 AI 时代的 Git 进程与磁盘风暴**：原版 Git 由多个独立执行程序组成（`git-gc`、`git-repack`、`git-pack-objects`、`git-fsmonitor--daemon`、`git-maintenance` 等），AI 编程工具高频轮询与提交时极易拖满 CPU 与硬盘 I/O。ZanGIT 用单进程纯 Zan 引擎直接完成本地读写，配合 `.git/index`（mtime/size）与 HEAD Tree 缓存，本地操作零 `git` 子进程，并内置 AI 时代资源守卫（扫描宿主机 `git*` 进程占用与 `.git/*.lock` 残留锁）。
- **原生皮肤 + 多仓库高效工作台**：基于标准 `Zan.Gui` 皮肤引擎（支持 `obsidian`、`slate`、`porcelain`、`shanmo`、`yueteng`、`frosted` 等内置皮肤与 `ThemeSettings` 抽屉）和原生虚拟化 `ListView<T>` 行控件，支持多仓库持久化工作区、目录批量扫描导入、点选提交/变更文件/分支、行级彩色 Diff 查看与单文件暂存/取消暂存/丢弃。

## 目录结构

- `src/core/` — 纯 Zan Git 引擎（单进程、零 `git` 子进程本地读写）
  - `GitOid.zan` — 20 字节 SHA-1 哈希零分配编解码与比较
  - `GitModels.zan` — 强类型领域模型（Commit / Tree / Index / Ref / Status / Diff / Stats）
  - `GitZlib.zan` — 基于 `Zan.IO.Compression.Deflate` 的 RFC 1950 Zlib 流解压缩
  - `GitPackReader.zan` — 原生 Packfile v2（`.idx` 二分查找 + `.pack` + `OFS_DELTA` / `REF_DELTA` 链还原）
  - `GitObjectStore.zan` — 松散对象 + Packfile 统一读取、有界缓存与原子对象写入
  - `GitIndex.zan` — 原生 `.git/index`（DIRC v2/v3/v4 读取、mtime/size 缓存跳过重复解析 + v2 排序写回与 SHA-1 校验）及层次化 Tree 构建
  - `GitIgnore.zan` — `.gitignore` 与 `.git/info/exclude` 规则匹配
  - `GitDiffEngine.zan` — 纯 Zan Myers $O((N+M)D)$ 行级 Diff 与 Unified Hunk 生成
  - `GitGraph.zan` — 提交历史 DAG 遍历与分支泳道布局
  - `GitRepository.zan` / `GitRepository.Ops.zan` — 仓库查询（HEAD Tree 缓存加速 `status`/`diff`、`log`/`stats`）与写操作（`init`/`stage`/`unstage`/`discard`/`commit`/`branch`/`checkout`/`tag` + 异步远端 `fetch`/`pull`/`push`）
  - `GitResourceGuard.zan` — 多仓库目录批量发现、`.git/*.lock` 锁检测、宿主机 `git*` 进程 CPU/内存扫描
  - `GitWorkspaceStore.zan` — 基于 `Zan.Json` 的 `~/.zangit/workspace.json` 多仓库与皮肤偏好持久化
- `src/cli/ZanGitCli.zan` — 同源高性能命令行工具 `zangit-cli`（内置 `bench` 性能对拍命令）
- `src/app/` — 原生 `Zan.Gui` 皮肤驱动多仓库工作台
  - `ZanGitApp.html` — 基于 `var(--*)` 皮肤 Token 的三栏工作台布局
  - `ZanGitRows.zan` — 5 类原生虚拟化 `ListView<T>` 行控件（`RepoCardRow`、`CommitGraphRow`、`StatusFileRow`、`BranchRefRow`、`DiffLineRow`）
  - `ZanGitApp.zan` — 多仓库管理、皮肤切换（`app.Skin.UseSkin` + `ThemeSettings.Toggle`）、`Form.RunBackground` 全异步非阻塞刷新与 AI 资源守卫面板
- `scripts/build.sh` — 一键编译 `build/zangit-cli` 与 `build/ZanGIT`
- `tests/verify_parity.sh` — 纯 Zan 读写与官方 `git fsck --full --strict` / `git log` / `git status` 对拍测试

## 编译与运行

```bash
# 编译 CLI 与 GUI（默认读取 /Users/qq/Desktop/zan-lang/build/zanc 与 /Users/qq/Desktop/zan-packages-split）
bash scripts/build.sh all

# 仅编译 CLI 或 GUI
bash scripts/build.sh cli
bash scripts/build.sh gui

# 启动多仓库桌面 GUI（可传入初始仓库路径，并自动加载 ~/.zangit/workspace.json）
./build/ZanGIT /path/to/your/repo

# CLI 使用与性能对拍
./build/zangit-cli -C /path/to/repo status
./build/zangit-cli -C /path/to/repo log -n 30
./build/zangit-cli -C /path/to/repo diff HEAD
./build/zangit-cli -C /path/to/repo bench
```

## 验证

```bash
bash tests/verify_parity.sh
```
