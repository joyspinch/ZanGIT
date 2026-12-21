# ZanGIT

基于 **Zan** 原生构建的跨平台高性能 Git 核心引擎与桌面工作台（`ZanGIT` GUI + `zangit` CLI）。

核心目标：摆脱 SourceGit 等传统套壳客户端频繁 `fork/exec` 官方 `git` CLI 导致的卡顿，用纯 Zan 直接实现 Git 对象存储、Packfile v2 索引与 Delta 解码、DIRC Index 二进制读写、Myers 行级 Diff、DAG 拓扑遍历与提交写入，同时通过标准 `Zan.Gui` 提供无阻塞异步桌面工作台。

## 目录结构

- `src/core/` — 纯 Zan Git 引擎（零 `git` 子进程本地读写）
  - `GitOid.zan` — 20 字节 SHA-1 哈希零分配编解码与比较
  - `GitModels.zan` — 强类型领域模型（Commit / Tree / Index / Ref / Status / Diff / Stats）
  - `GitZlib.zan` — 基于 `Zan.IO.Compression.Deflate` 的 RFC 1950 Zlib 流解压缩
  - `GitPackReader.zan` — 原生 Packfile v2（`.idx` 二分查找 + `.pack` + `OFS_DELTA` / `REF_DELTA` 链还原）
  - `GitObjectStore.zan` — 松散对象 + Packfile 统一读取、有界缓存与原子对象写入
  - `GitIndex.zan` — 原生 `.git/index`（DIRC v2/v3/v4 读取 + v2 排序写回与 SHA-1 校验）及层次化 Tree 构建
  - `GitIgnore.zan` — `.gitignore` 与 `.git/info/exclude` 规则匹配
  - `GitDiffEngine.zan` — 纯 Zan Myers $O((N+M)D)$ 行级 Diff 与 Unified Hunk 生成
  - `GitGraph.zan` — 提交历史 DAG 遍历与分支泳道布局
  - `GitRepository.zan` / `GitRepository.Ops.zan` — 仓库查询（`status`/`log`/`diff`/`stats`）与写操作（`init`/`stage`/`unstage`/`discard`/`commit`/`branch`/`checkout`/`tag` + 异步远端 `fetch`/`pull`/`push`）
- `src/cli/ZanGitCli.zan` — 同源高性能命令行工具 `zangit`（内置 `bench` 性能对拍命令）
- `src/app/ZanGitApp.zan` + `ZanGitApp.html` — 原生 `Zan.Gui` 桌面工作台（Flow/Grid 单轨布局、明暗主题切换、`Form.RunBackground` 全异步非阻塞刷新）
- `scripts/build.sh` — 一键编译 `build/zangit` 与 `build/ZanGIT`
- `tests/verify_parity.sh` — 纯 Zan 读写与官方 `git fsck --full --strict` / `git log` / `git status` 对拍测试

## 编译与运行

```bash
# 编译 CLI 与 GUI（默认读取 /Users/qq/Desktop/zan-lang/build/zanc 与 /Users/qq/Desktop/zan-packages-split）
bash scripts/build.sh all

# 仅编译 CLI 或 GUI
bash scripts/build.sh cli
bash scripts/build.sh gui

# 启动桌面 GUI（可传入初始仓库路径）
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
