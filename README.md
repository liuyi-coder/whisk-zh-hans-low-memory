# Whisk 简体中文低内存版

> 这是 Whisk 的非官方修改版，由 AI 辅助维护。正式包适用于 macOS 14 及以上的 Apple 芯片 Mac，使用 Ad Hoc 签名，未经 Apple 公证，可能被系统拦截。
> This unofficial build for Apple silicon requires macOS 14 or later. It is ad hoc signed and has not been notarized by Apple.
> 🤖 本仓库内容由 AI 生成。 / This repository is AI-generated.

按 **⇧⌘V** 打开剪贴板历史。想找刚从某个应用复制的内容？点击顶部叠放的应用图标，选中来源，再用滚轮浏览匹配的卡片。

## [下载 v1.0.7 正式版 · 构建 10703](https://github.com/liuyi-coder/whisk-zh-hans-low-memory/releases/tag/v1.0.7-zh-hans-low-memory.10703)

下载 `Whisk-1.0.7-10703-zh-Hans-arm64.zip` 并解压。先从菜单栏退出 Whisk 和 Whisk Trial，备份旧应用及 `~/Library/Application Support/Whisk/`，再把 `Whisk.app` 放入应用程序文件夹。首次启动可能需要重新授权。按 ⇧⌘V 打开历史面板。

本版沿用 v1.0.3 汉化版和上游应用的标识及默认历史目录，不能与它们并行使用。独立测试版的历史和设置不会自动迁入。汉化版关闭上游自动更新，请从本仓库下载后续版本。

## 10703 新功能

- **最近应用叠放**。顶部显示最近三个可筛选的来源应用，同一应用只显示一次。从不同应用复制相同内容时，卡片更新为最近一次已知来源，保留置顶状态。
- **横向展开，多选筛选**。点击图标组，应用按最近使用顺序从左到右排列。点击应用可选中或取消，数字显示已选数量。点击左侧图标组即可收起。
- **滚轮横向浏览**。鼠标放在顶部筛选栏或下方历史卡片上，上下拨动滚轮即可横向浏览该行。触控板仍可左右滑动。
- **边缘变速**。鼠标停在左右边缘时自动滚动。越靠边越快，往中间挪一点就减速，离开边缘即停止。

应用顺序以保留的历史记录为准。从 Whisk 再次使用旧卡片时，对应来源也会前移。按内容类型或置顶状态筛选时，列表只展示相关来源和已选应用。

## 中文说明

- 基于上游 [`nathan-poncet/whisk`](https://github.com/nathan-poncet/whisk) `v1.0.7`，采用 GPL-3.0-or-later 许可。
- 非官方简体中文、英文、法文界面修改版，默认简体中文，可在设置中切换。
- 复制成功提示音（灵感来自 Paste）：成功记录新剪贴板内容后播放提示音，默认开启，可关闭，支持 17 种音效和试听。
- 低内存修改：来源应用图标缩至 32×32 后取色；缩略图缓存上限 32 MiB；只预热前 24 张卡片；关闭历史面板时清空缓存。
- 已知限制：SQLite 历史图片仍会全量读入内存；v1.0.7 在本地运行 Swift Testing，实际 RSS 对比尚未完成。

## English

Build 10703 stacks the three most recent source apps. Click the stack to expand a horizontal list, newest first, and select multiple apps. Use the mouse wheel over either row to scroll horizontally. Hover closer to an edge to speed up and move inward to slow down or stop.

- Based on upstream [`nathan-poncet/whisk`](https://github.com/nathan-poncet/whisk) `v1.0.7`, licensed under GPL-3.0-or-later.
- Unofficial Simplified Chinese, English and French UI modification; defaults to Simplified Chinese and can be changed in Settings.
- Copy success sound (inspired by Paste): plays after Whisk successfully records a new clipboard item; on by default, configurable, with 17 sounds and preview.
- Low-memory changes: source app icons are sampled at 32×32; thumbnail cache is capped at 32 MiB; only the first 24 cards are prewarmed; cache is cleared when the history panel closes.
- Known limits: SQLite history images are still loaded fully into memory; memory savings under everyday use have not been measured.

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
BUILD_NUMBER=10703 WHISK_LOCALIZED=1 bash scripts/build-app.sh 1.0.7 native
```

需要独立测试版时，将 `WHISK_LOCALIZED=1` 换为 `WHISK_TRIAL=1`。测试版使用独立偏好设置和 `~/Library/Application Support/Whisk-Trial-1.0.7/`。本次发布使用本地 macOS 26.5 SDK，通过 SDKROOT 指定。

## 许可证

- 上游 Whisk：GPL-3.0-or-later，版权归属 Nathan Poncet。
- 本仓库修改、简体中文资源和自制提示音：GPL-3.0-or-later。
- 小米提示音：来源见 `Sources/Whisk/Resources/CopySounds/Xiaomi/SOURCE.md`，按 GPL-3.0-or-later 授权。
- 详见 `LICENSE` 与 `LICENSE-EXCEPTION-APP-STORE.md`。
