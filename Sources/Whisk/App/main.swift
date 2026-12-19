import AppKit

let app = NSApplication.shared
#if WHISK_TRIAL
    TrialLaunch.check()
#endif
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
