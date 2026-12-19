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
   - 设置中默认开启，可关闭，支持 17 种音效和试听。

3. 低内存修改
   - `Sources/Whisk/App/Views/SourceAppStyle.swift`：来源应用图标先缩至 32×32 再取色，避免完整图标位图长期驻留。
   - `Sources/Whisk/App/Views/ItemCardView.swift`：缩略图缓存上限 32 MiB，只预热前 24 张卡片。
   - `Sources/Whisk/App/PanelController.swift`：关闭历史面板时清空缓存。
   - `Sources/Whisk/Adapters/Gateways/SQLiteHistoryStore.swift`：历史图片仍会全量读入内存，按需读取尚未完成。

4. 构建 10703 的来源筛选与滚动
   - 顶部叠放最近三个来源应用，展开后横向排列，支持多选。重复复制时更新最近已知来源，保留原卡片标识和置顶状态。
   - 筛选栏和历史卡片分别响应滚轮与边缘悬停。越靠近边缘，滚动越快。

### 已知问题

- v1.0.7 在本地运行 Swift Testing；实际 RSS 对比尚未完成。
- 低内存修改尚未做实际 RSS 对比，不能承诺解决约 700 MB 常驻占用。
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
   - The setting is on by default, can be turned off, and offers 17 sounds with preview.

3. Low-memory changes
   - `Sources/Whisk/App/Views/SourceAppStyle.swift`: source app icons are sampled at 32×32 before color extraction.
   - `Sources/Whisk/App/Views/ItemCardView.swift`: thumbnail cache is capped at 32 MiB and only the first 24 cards are prewarmed.
   - `Sources/Whisk/App/PanelController.swift`: cache is cleared when the history panel closes.
   - `Sources/Whisk/Adapters/Gateways/SQLiteHistoryStore.swift`: history images are still loaded fully into memory; lazy loading is not implemented yet.

4. Source filters and scrolling in build 10703
   - The three most recent source apps expand into a horizontal multi-select list. Duplicate captures update the last known source while keeping the card identity and pin.
   - Both rows support vertical mouse wheels and variable-speed edge scrolling.

### Known issues

- Version 1.0.7 was tested locally with Swift Testing.
- No real RSS comparison has been done for the low-memory changes; they do not guarantee fixing the roughly 700 MB resident usage.
- The release is ad hoc signed and not notarized; macOS may block it.
- The trial uses `com.liuyicoder.whisk.trial`. Regular builds retain `com.nathanponcet.whisk`.

### Source structure

- `Entities/`: `History`, `ClipboardItem`, `Payload`, `SourceApp`, etc.
- `UseCases/`: pure logic for capture, search, filter, delete, undo and retention.
- `Adapters/`: `ClipboardController`, `HistoryPresenter`, `SQLiteHistoryStore`, `AppKitPasteboard`, etc.
- `App/`: SwiftUI views, panel, menu bar, hot key and composition root.
