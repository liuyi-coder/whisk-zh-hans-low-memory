# Whisk 简体中文低内存版

> ⚠️ 警告：这是非官方修改版，测试包采用 Ad Hoc 签名，未经公证，仅测试用途，可能被 macOS 拦截；试用前先退出旧版 Whisk；低内存优化未完成，不保证解决高内存占用。
> ⚠️ Warning: Unofficial modification. The local trial uses an ad hoc signature and is not notarized. Quit the installed Whisk before starting the trial. The low-memory work is incomplete and does not guarantee lower memory usage.
> 🤖 本仓库内容由 AI 生成。 / This repository is AI-generated.

## 中文说明

- 基于上游 [`nathan-poncet/whisk`](https://github.com/nathan-poncet/whisk) `v1.0.7`，采用 GPL-3.0-or-later 许可。
- 非官方简体中文、英文、法文界面修改版，默认简体中文，可在设置中切换。
- 复制成功提示音（灵感来自 Paste）：成功记录新剪贴板内容后播放提示音，默认开启，可关闭，支持 17 种音效和试听。
- 低内存修改：来源应用图标缩至 32×32 后取色；缩略图缓存上限 32 MiB；只预热前 24 张卡片；关闭历史面板时清空缓存。
- 已知限制：SQLite 历史图片仍会全量读入内存；v1.0.7 在本地运行 Swift Testing，实际 RSS 对比尚未完成。

## English

- Based on upstream [`nathan-poncet/whisk`](https://github.com/nathan-poncet/whisk) `v1.0.7`, licensed under GPL-3.0-or-later.
- Unofficial Simplified Chinese, English and French UI modification; defaults to Simplified Chinese and can be changed in Settings.
- Copy success sound (inspired by Paste): plays after Whisk successfully records a new clipboard item; on by default, configurable, with 17 sounds and preview.
- Low-memory changes: source app icons are sampled at 32×32; thumbnail cache is capped at 32 MiB; only the first 24 cards are prewarmed; cache is cleared when the history panel closes.
- Known limits: SQLite history images are still loaded fully into memory; the trial uses local Swift Testing and real RSS comparisons are not complete.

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

## 构建本地测试包

在这份已合入 v1.0.7 的工作副本根目录运行以下命令。此机器的命令行工具缺少 macOS 27.3 SDK 所需的 SwiftUI 宏插件，因此本次指定本机已有的 26.5 SDK。

```sh
SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk WHISK_TRIAL=1 bash scripts/build-app.sh 1.0.7 native
```

输出为 `dist/Whisk Trial.app`。测试构建自动启用汉化，关闭上游更新，使用独立偏好设置和 `~/Library/Application Support/Whisk-Trial-1.0.7/`，忽略外部历史目录覆盖。旧版仍运行时，测试版会提示并退出。测试版初始排除列表为空，默认关闭链接预览。

## 许可证

- 上游 Whisk：GPL-3.0-or-later，版权归属 Nathan Poncet。
- 本仓库修改、简体中文资源和自制提示音：GPL-3.0-or-later。
- 小米提示音：来源见 `Sources/Whisk/Resources/CopySounds/Xiaomi/SOURCE.md`，按 GPL-3.0-or-later 授权。
- 详见 `LICENSE` 与 `LICENSE-EXCEPTION-APP-STORE.md`。
