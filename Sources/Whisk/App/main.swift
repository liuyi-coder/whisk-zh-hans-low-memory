import AppKit

let app = NSApplication.shared
#if WHISK_TRIAL
    TrialLaunch.check()
#elseif WHISK_LOCALIZED
    // Verify the packaged build without opening history, registering hotkeys or reading the pasteboard.
    if CommandLine.arguments.contains("--verify-package") {
        guard Bundle.main.bundleIdentifier == TrialLaunch.installedID,
            !Distribution.current.checksForUpdates,
            (try? HistoryStorage.defaultDirectory(environment: [:]).lastPathComponent) == "Whisk",
            Bundle.whiskResources.bundleURL.path.hasPrefix(Bundle.main.bundleURL.path + "/Contents/Resources/"),
            localized("Clipboard Access", language: .simplifiedChinese) == "剪贴板访问权限",
            CopySoundOption.allCases.allSatisfy({ CopySoundFeedback.soundURL(for: $0) != nil })
        else { exit(1) }
        print("Whisk localized release verified")
        exit(0)
    }
#endif
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
