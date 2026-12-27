# Whisk 简体中文低内存版

> 这是 Whisk 的非官方修改版，由 AI 辅助维护。正式包适用于 macOS 14 及以上的 Apple 芯片 Mac，使用 Ad Hoc 签名，未经 Apple 公证，可能被系统拦截。
> This unofficial build for Apple silicon requires macOS 14 or later. It is ad hoc signed and has not been notarized by Apple.
> 🤖 本仓库内容由 AI 生成。 / This repository is AI-generated.

按 **⇧⌘V** 打开剪贴板历史。想找刚从某个应用复制的内容？点击顶部叠放的应用图标，选中来源，再用滚轮浏览匹配的卡片。

## [下载 v1.0.7 正式版 · 构建 10707](https://github.com/liuyi-coder/whisk-zh-hans-low-memory/releases/tag/v1.0.7-zh-hans-low-memory.10707)

下载 `Whisk-1.0.7-10707-zh-Hans-arm64.zip` 并解压。先从菜单栏退出 Whisk 和 Whisk Trial，备份旧应用及 `~/Library/Application Support/Whisk/`，再把 `Whisk.app` 放入应用程序文件夹。首次启动或重新签名后，如出现点击卡片仅复制不自动粘贴，请在「系统设置 → 隐私与安全性 → 辅助功能」中移除旧 Whisk 条目并重新添加 `/Applications/Whisk.app` 后重启。按 ⇧⌘V 打开历史面板。

本版沿用 v1.0.3 汉化版和上游应用的标识及默认历史目录，不能与它们并行使用。独立测试版的历史和设置不会自动迁入。汉化版关闭上游自动更新，请从本仓库下载后续版本。

## 10704–10707 主要更新

- **深度低内存与存储架构（10704）**：SQLite 图片与 RTF 按需读取、增量保存，并在磁盘保留最多 20 步撤销记录；面板隐藏时暂停全量派生；链接预览默认开启且图片缓存受限（16 MiB），卡片缩略图缓存上限 32 MiB。
- **秒开面板与微缩略图（10705）**：新增可空 `image_thumb BLOB` 微缩略图列（≤480px，不透明 JPEG 0.80 / 透明 PNG）及独立只读 WAL 连接（复用预编译语句）；历史图片后台静默回填；关窗保留前 16 张热卡片与轻量文本/高亮缓存，重开免重建毛玻璃与全量文本重算；未命中缩略图异步加载，链接预览图缓存跨关窗保留并在淘汰后自动重拉。
- **复制音效零延迟与增量 SQLite（10706）**：`SQLiteHistoryStore` 增加内存指纹与排序缓存（仅 `COMMIT` 后更新、回滚即失效），未变更条目零 SQLite 查询直接跳过、`ordering` 小幅变更（≤32）增量更新；`CopySoundFeedback` 改为 `AVAudioPlayer(data:)` 预加载并复用；启用音效且未暂停时轮询收紧至 `0.08s` 无容差并申请 `.latencyCritical` 活动断言（静音或暂停退回 `0.25s` 并释放）。
- **设置页试听优化（10707）**：设置页切换音效与点击试听走 `preview(_:)` 先停后播，快速切换长音效时立即试听新选项；日常连续复制仍不打断。

本机 18 小时真实运行采样（`10706`，3,695 条记录 / 569 张图片 / 654 MB 历史库）：常驻物理内存稳定在 **169.4 MiB**（峰值 **184.3 MiB**，对比 `10703` 的 **865.1 MiB** / 峰值 **931.9 MiB** 下降约 80%），平均 CPU **0.10%**，无崩溃与阻断休眠断言。不同使用场景与历史规模下数值会有所差异。

## 10703 功能

- **最近应用叠放**。顶部显示最近三个可筛选的来源应用，同一应用只显示一次。从不同应用复制相同内容时，卡片更新为最近一次已知来源，保留置顶状态。
- **横向展开，多选筛选**。点击图标组，应用按最近使用顺序从左到右排列。点击应用可选中或取消，数字显示已选数量。点击左侧图标组即可收起。
- **滚轮横向浏览**。鼠标放在顶部筛选栏或下方历史卡片上，上下拨动滚轮即可横向浏览该行。触控板仍可左右滑动。
- **边缘变速**。鼠标停在左右边缘时自动滚动。越靠边越快，往中间挪一点就减速，离开边缘即停止。

应用顺序以保留的历史记录为准。从 Whisk 再次使用旧卡片时，对应来源也会前移。按内容类型或置顶状态筛选时，列表只展示相关来源和已选应用。

## 中文说明

- 基于上游 [`nathan-poncet/whisk`](https://github.com/nathan-poncet/whisk) `v1.0.7`，采用 GPL-3.0-or-later 许可。
- 非官方简体中文、英文、法文界面修改版，默认简体中文，可在设置中切换。
- 复制成功提示音（灵感来自 Paste）：成功记录新剪贴板内容后播放提示音，默认开启，可关闭，支持 17 种音效和试听。
- 低内存与秒开修改：来源应用图标缩至 32×32 后取色；SQLite 图片/RTF 按需读取与增量保存；微缩略图缓存上限 32 MiB；链接预览默认开启且图片缓存上限 16 MiB。

## English

### [Download v1.0.7 · Build 10707](https://github.com/liuyi-coder/whisk-zh-hans-low-memory/releases/tag/v1.0.7-zh-hans-low-memory.10707)

- **Deep low-memory storage (10704)**: on-demand SQLite image/RTF reads, incremental persistence, disk-retained 20-step undo, suspended presentation while hidden, and bounded image caches (32 MiB card thumbnails, 16 MiB link previews — link previews remain enabled by default).
- **Instant-open panel & micro-thumbnails (10705)**: nullable `image_thumb BLOB` column (≤480px, JPEG 0.80 opaque / PNG transparent), dedicated read-only WAL connection with reused statements, silent background thumbnail backfill, retained top-16 hot cards and lightweight presenter cache across closes, async thumbnail loading, and eviction-safe link preview image refetching.
- **Low-latency copy sound & incremental SQLite (10706)**: in-memory `ContentFingerprint` and `OrderingEntry` caches (updated only after `COMMIT`, reset on rollback) skip unchanged rows without touching overflow pages and update small `ordering` diffs incrementally; `CopySoundFeedback` preloads and reuses `AVAudioPlayer(data:)`; polling switches to `0.08s` (zero tolerance, `.latencyCritical` assertion) while active and unmuted, relaxing to `0.25s` when paused or muted.
- **Settings audition polish (10707)**: Settings sound previews call `preview(_:)` to interrupt any active sound immediately while rapid copies remain non-interrupting.

An 18-hour local sampling on build `10706` (3,695 items / 569 images / 654 MB DB) stayed at **169.4 MiB** physical footprint (peak **184.3 MiB**, down ~80% from **865.1 MiB** / peak **931.9 MiB** on `10703`) with **0.10%** average CPU and zero crashes or sleep blockers. Results vary with history size and usage.

Build 10703 stacks the three most recent source apps. Click the stack to expand a horizontal list, newest first, and select multiple apps. Use the mouse wheel over either row to scroll horizontally. Hover closer to an edge to speed up and move inward to slow down or stop.

- Based on upstream [`nathan-poncet/whisk`](https://github.com/nathan-poncet/whisk) `v1.0.7`, licensed under GPL-3.0-or-later.
- Unofficial Simplified Chinese, English and French UI modification; defaults to Simplified Chinese and can be changed in Settings.
- Copy success sound (inspired by Paste): plays after Whisk successfully records a new clipboard item; on by default, configurable, with 17 sounds and preview.
- Low-memory & instant-open changes: 32×32 icon color sampling, lazy SQLite blobs, 32 MiB thumbnail LRU cache, and 16 MiB link preview image cache.

## 功能

- 剪贴板历史、搜索、过滤、置顶、撤销、粘贴队列、拖放、预览。
- 简体中文、英文、法文界面，默认简体中文。
- 复制成功提示音（灵感来自 Paste），默认开启，可关闭，17 种音效，支持试听。
- 低内存修改：图标取色缩小到 32×32、缩略图缓存 32 MiB、前 24 张预热、关闭面板清空缓存。

## 源码结构

- `Sources/Whisk/Entities/`：`History`、`ClipboardItem`、`Payload`、`SourceApp` 等实体。
- `Sources/Whisk/UseCases/`：复制捕获、搜索过滤、删除、撤销、保留策略等纯逻辑。
- `Sources/Whisk/Adapters/`：`ClipboardController`、`HistoryPresenter`、`SQLiteHistoryStore`、`AppKitPasteboard` 等适配器。
- `Sources/Whisk/App/`：SwiftUI 视图、面板、菜单栏、热键和组合根。
- 本地化资源：`Sources/Whisk/Resources/zh-Hans.lproj/`、`en.lproj/`、`fr.lproj/`。
- 提示音资源：`Sources/Whisk/Resources/CopySounds/`。
- 低内存相关：`Sources/Whisk/App/Views/SourceAppStyle.swift`、`Sources/Whisk/App/Views/ItemCardView.swift`、`Sources/Whisk/App/PanelController.swift`。

## 构建

在项目根目录用 Swift 6 工具链构建当前架构的正式版。输出为 `dist/Whisk.app`。

```sh
BUILD_NUMBER=10707 WHISK_LOCALIZED=1 bash scripts/build-app.sh 1.0.7 native
```

需要独立测试版时，将 `WHISK_LOCALIZED=1` 换为 `WHISK_TRIAL=1`。测试版使用独立偏好设置和 `~/Library/Application Support/Whisk-Trial-1.0.7/`。本次发布使用本地 macOS 26.5 SDK，通过 SDKROOT 指定。

## 许可证

- 上游 Whisk：GPL-3.0-or-later，版权归属 Nathan Poncet。
- 本仓库修改、简体中文资源和自制提示音：GPL-3.0-or-later。
- 小米提示音：来源见 `Sources/Whisk/Resources/CopySounds/Xiaomi/SOURCE.md`，按 GPL-3.0-or-later 授权。
- 详见 `LICENSE` 与 `LICENSE-EXCEPTION-APP-STORE.md`。
