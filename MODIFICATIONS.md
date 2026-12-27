# 修改说明 / Modifications

> 这是 Whisk 的非官方修改版，由 AI 辅助维护。正式包适用于 macOS 14 及以上的 Apple 芯片 Mac，使用 Ad Hoc 签名，未经 Apple 公证，可能被系统拦截。
> This unofficial build for Apple silicon requires macOS 14 or later. It is ad hoc signed and has not been notarized by Apple.
> 🤖 本仓库内容由 AI 生成。 / This repository is AI-generated.

## 中文说明

### 基线

- 上游仓库：`https://github.com/nathan-poncet/whisk`
- 上游版本：`v1.0.7`，提交 `e6bf90e`
- 本仓库分支：`zh-hans`
- 许可证：GPL-3.0-or-later

### 主要修改

1. 简体中文、英文、法文界面
   - 新增 `Sources/Whisk/Resources/zh-Hans.lproj/`。
   - 新增 `Sources/Whisk/Adapters/Presenters/Localization.swift`，默认简体中文，可在设置中切换 English、Français、跟随系统。
   - 新增 `scripts/check-localization-catalogs.py`，检查三种语言的键和格式占位符一致。

2. 复制成功提示音（灵感来自 Paste）
   - 新增 `Sources/Whisk/App/CopySoundFeedback.swift`。
   - 新增 `Sources/Whisk/Resources/CopySounds/`，包含 14 个自制短音效和 3 个小米自然音效。
   - `ClipboardController` 只在成功记录新剪贴板内容后触发；暂停记录、来源排除、权限拒绝、Whisk 自身写回时不播放。
   - 设置中默认开启，可关闭，支持 17 种音效和试听；10707 起设置页试听走 `preview(_:)` 先停后播，快速切换长音效时立即试听新选项，日常连续复制仍不打断。
   - 10706 消除复制音效延迟：`CopySoundFeedback` 改为 `AVAudioPlayer(data:)` 预加载并复用（失败时单次重建重试）；`AppDelegate` 在启用音效且未暂停时切为 `0.08s` 无容差轮询并申请 `.latencyCritical` 活动断言（静音或暂停时退回 `0.25s` 并释放）；`ClipboardController` 缓存 `undoRetainedIDs` 并在 `store.save` 后、`refresh()` 前立即触发音效。

3. 低内存与秒开修改
   - `Sources/Whisk/App/Views/SourceAppStyle.swift`：来源应用图标先缩至 32×32 再取色，避免完整图标位图长期驻留。
   - `Sources/Whisk/Adapters/Gateways/SQLiteHistoryStore.swift`：图片和 RTF 按需读取、增量保存并在磁盘保留撤销内容；10705 新增可空 `image_thumb BLOB` 微缩略图列（≤480px，不透明存 JPEG 0.80、含透明像素存 PNG），并维护独立 `SQLITE_OPEN_READONLY` WAL 只读连接及复用预编译语句，隔离读写锁争抢。新图片同步生成微缩略图，历史图片由后台低优先级任务逐张静默回填及按需懒回填。10706 新增 `PRAGMA cache_size = -16000` 与内存 `ContentFingerprint` / `OrderingEntry` 缓存（仅 `COMMIT` 后更新、回滚即失效），未变更条目零 SQLite 查询直接跳过、`ordering` 小幅变更（≤32）增量 upsert/delete 并按需清理孤儿行。
   - `Sources/Whisk/Entities/ClipboardItem.swift` / `History.swift` / `ContentCategory.swift`：10706 稀疏化 `detachingPersistedBlobs()` 并将 `Payload.readsAsCode(_:)` 限制在文本前 4,000 字符。
   - `Sources/Whisk/App/Views/ItemCardView.swift`：使用 32 MiB 成本上限的 LRU 缩略图字典，未命中时走 `.userInitiated` 异步队列读微缩略图并解码（不阻塞主线程）；关窗改为保留首屏热卡片缩略图并裁掉滑过的旧缓存。
   - `Sources/Whisk/Adapters/Controllers/ClipboardController.swift` / `Sources/Whisk/App/PanelController.swift`：10705 关窗保留 `HistoryPresenter` 轻量文字/高亮缓存（不含原图）与前 16 张热卡片状态，消除重开毛玻璃重建与全量文本重算；隐藏期仍暂停全量派生，新捕获图片时仅单独预热该张微缩略图。
   - `Sources/Whisk/App/Views/LinkPreviewStore.swift`：10705 不再在关窗时强行清空 16 MiB 链接图 `NSCache`，并跟踪原有图标/封面标记，确保图像被系统缓存淘汰后可自动重新拉取而不会永久丢图。

4. 构建 10703 的来源筛选与滚动
   - 顶部叠放最近三个来源应用，展开后横向排列，支持多选。重复复制时更新最近已知来源，保留原卡片标识和置顶状态。
   - 筛选栏和历史卡片分别响应滚轮与边缘悬停。越靠近边缘，滚动越快。

### 已知问题

- 本机真实运行采样：10703 物理占用 865.1 MiB（峰值 931.9 MiB）；10706 连续运行约 18 小时后物理占用稳定在 169.4 MiB（峰值 184.3 MiB），平均 CPU 0.10%，数据库 654 MB / 3,695 条记录 / 569 张图片。不同使用场景与历史规模下数值会有所差异。
- 正式包为 Ad Hoc 签名、未公证，macOS 可能拦截。
- 独立试用包使用 `com.liuyicoder.whisk.trial`，普通构建仍使用 `com.nathanponcet.whisk`。

### 源码结构

- `Entities/`：`History`、`ClipboardItem`、`Payload`、`SourceApp` 等。
- `UseCases/`：复制捕获、搜索过滤、删除、撤销、保留策略等纯逻辑。
- `Adapters/`：`ClipboardController`、`HistoryPresenter`、`SQLiteHistoryStore`、`AppKitPasteboard` 等。
- `App/`：SwiftUI 视图、面板、菜单栏、热键和组合根。

## English

### Baseline

- Upstream: `https://github.com/nathan-poncet/whisk`
- Upstream release: `v1.0.7`, commit `e6bf90e`
- Branch: `zh-hans`
- License: GPL-3.0-or-later

### Main changes

1. Simplified Chinese, English and French UI
   - Added `Sources/Whisk/Resources/zh-Hans.lproj/`.
   - Added `Sources/Whisk/Adapters/Presenters/Localization.swift`; defaults to Simplified Chinese and supports English, French and Follow System.
   - Added `scripts/check-localization-catalogs.py` to verify keys and format placeholders across all three languages.

2. Copy success sound (inspired by Paste)
   - Added `Sources/Whisk/App/CopySoundFeedback.swift`.
   - Added `Sources/Whisk/Resources/CopySounds/` with 14 original short sounds and 3 Xiaomi nature sounds.
   - `ClipboardController` triggers the sound only after a new clipboard item is successfully recorded; it stays silent when recording is paused, the source is excluded, access is denied, or Whisk itself wrote to the clipboard.
   - The setting is on by default, can be turned off, and offers 17 sounds with preview. Starting in build 10707, Settings auditions call `preview(_:)` to stop any active sound so rapid switching plays immediately, while regular copies remain non-interrupting.
   - Build 10706 eliminates copy sound lag: `CopySoundFeedback` uses preloaded, reused `AVAudioPlayer(data:)` instances (with a single rebuild retry on failure); `AppDelegate` switches to `0.08s` zero-tolerance polling with a `.latencyCritical` activity assertion while active and unmuted (returning to `0.25s` and releasing the assertion when paused or muted); `ClipboardController` caches `undoRetainedIDs` and plays the sound right after `store.save` before `refresh()`.

3. Low-memory and instant-open changes
   - `Sources/Whisk/App/Views/SourceAppStyle.swift`: source app icons are sampled at 32×32 before color extraction.
   - `Sources/Whisk/Adapters/Gateways/SQLiteHistoryStore.swift`: images and RTF load on demand, changes are persisted incrementally, and undo content remains on disk. Build 10705 adds a nullable `image_thumb BLOB` column (max 480px; JPEG 0.80 when opaque, PNG when transparent) plus a dedicated `SQLITE_OPEN_READONLY` WAL reader connection with reused prepared statements to eliminate read/write lock contention. New images generate thumbnails on save; legacy rows are lazily or silently backfilled one at a time in the background. Build 10706 adds `PRAGMA cache_size = -16000` and in-memory `ContentFingerprint` / `OrderingEntry` caches (updated only after `COMMIT`, invalidated on rollback) to skip unchanged rows with zero SQLite reads, apply incremental `ordering` upsert/delete (for diffs up to 32), and clean up orphans conditionally.
   - `Sources/Whisk/Entities/ClipboardItem.swift` / `History.swift` / `ContentCategory.swift`: build 10706 makes `detachingPersistedBlobs()` sparse and limits `Payload.readsAsCode(_:)` to the first 4,000 characters.
   - `Sources/Whisk/App/Views/ItemCardView.swift`: uses a 32 MiB cost-bounded LRU thumbnail cache and loads misses asynchronously on a `.userInitiated` queue without blocking the main thread; closing trims scrolled-past entries while keeping the first-screen hot thumbnails.
   - `Sources/Whisk/Adapters/Controllers/ClipboardController.swift` / `Sources/Whisk/App/PanelController.swift`: build 10705 retains the lightweight `HistoryPresenter` text/highlight cache and the first 16 hot cards on close to avoid glass layer rebuilds and full-history recomputation; background captures still skip full presentation and prewarm only a newly captured image thumbnail.
   - `Sources/Whisk/App/Views/LinkPreviewStore.swift`: build 10705 stops clearing the 16 MiB link image `NSCache` on close and tracks whether a link originally had an icon/image so cache evictions recover cleanly.

4. Source filters and scrolling in build 10703
   - The three most recent source apps expand into a horizontal multi-select list. Duplicate captures update the last known source while keeping the card identity and pin.
   - Both rows support vertical mouse wheels and variable-speed edge scrolling.

### Known issues

- Version 1.0.7 was tested locally with Swift Testing.
- Local sampling: build 10703 reached 865.1 MiB physical footprint (peak 931.9 MiB); build 10706 after ~18 hours of uptime stabilized at 169.4 MiB (peak 184.3 MiB) with 0.10% average CPU on a 654 MB database (3,695 items / 569 images). Memory use varies with history and activity.
- The release is ad hoc signed and not notarized; macOS may block it.
- The trial uses `com.liuyicoder.whisk.trial`. Regular builds retain `com.nathanponcet.whisk`.

### Source structure

- `Entities/`: `History`, `ClipboardItem`, `Payload`, `SourceApp`, etc.
- `UseCases/`: pure logic for capture, search, filter, delete, undo and retention.
- `Adapters/`: `ClipboardController`, `HistoryPresenter`, `SQLiteHistoryStore`, `AppKitPasteboard`, etc.
- `App/`: SwiftUI views, panel, menu bar, hot key and composition root.
