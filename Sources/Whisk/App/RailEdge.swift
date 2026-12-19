import AppKit
import SwiftUI

enum RailMotion {
    // Points per second. Ease in from the inner boundary, with fine control
    // near the screen edge. Shorter rows use a lower top speed.
    static func velocity(x: CGFloat, width: CGFloat, limit: CGFloat) -> CGFloat {
        guard width > 0, x >= 0, x <= width else { return 0 }
        let zone = min(72, width / 4)
        let depth = max(0, 1 - min(x, width - x) / zone)
        return (x < width / 2 ? -limit : limit) * depth * depth
    }

    static func wheel(x: CGFloat, y: CGFloat, precise: Bool) -> CGFloat? {
        guard abs(y) > abs(x) else { return nil }
        return precise ? -y : max(-480, min(480, -y * 80))
    }

    @discardableResult
    static func advance(_ scroll: NSScrollView, by distance: CGFloat) -> Bool {
        let clip = scroll.contentView
        let start = clip.bounds
        var target = start
        target.origin.x += distance
        let offset = clip.constrainBoundsRect(target).origin
        guard abs(offset.x - start.minX) > 0.001 else { return false }
        clip.scroll(to: NSPoint(x: offset.x, y: start.minY))
        scroll.reflectScrolledClipView(clip)
        return true
    }
}

/// Placed inside the scroll content so each row uses its own native viewport.
struct RailInput: NSViewRepresentable {
    let limit: CGFloat

    func makeNSView(context: Context) -> RailSensor {
        let sensor = RailSensor()
        sensor.limit = limit
        return sensor
    }

    func updateNSView(_ view: RailSensor, context: Context) { view.limit = limit }
}

final class RailSensor: NSView {
    var limit: CGFloat = 0
    private var monitor: Any?
    private var task: Task<Void, Never>?
    private var speed: CGFloat = 0
    private var remainder: CGFloat = 0

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stop()
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        guard window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [
            .mouseMoved, .scrollWheel, .keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown,
        ]) { [weak self] event in
            let consumed = MainActor.assumeIsolated { self?.handle(event) == true }
            return consumed ? nil : event
        }
    }

    deinit {
        task?.cancel()
        if let monitor { NSEvent.removeMonitor(monitor) }
    }

    private func handle(_ event: NSEvent) -> Bool {
        guard event.type == .mouseMoved || event.type == .scrollWheel,
            let window, event.window === window, let scroll = enclosingScrollView
        else { stop(); return false }
        let point = scroll.convert(event.locationInWindow, from: nil)
        guard scroll.bounds.contains(point) else { stop(); return false }
        if event.type == .scrollWheel {
            stop()
            guard !event.modifierFlags.contains(.command),
                let delta = RailMotion.wheel(
                    x: event.scrollingDeltaX, y: event.scrollingDeltaY,
                    precise: event.hasPreciseScrollingDeltas)
            else { return false }
            MouseActivity.lastMove = .distantPast
            RailMotion.advance(scroll, by: delta)
            return true
        }
        let next = RailMotion.velocity(x: point.x - scroll.bounds.minX, width: scroll.bounds.width, limit: limit)
        guard abs(next) >= 12 else { stop(); return false }
        if next.sign != speed.sign { stop() }
        speed = next
        if task == nil {
            task = Task { @MainActor [weak self] in
                do {
                    try await Task.sleep(for: .milliseconds(160))
                    var previous = ProcessInfo.processInfo.systemUptime
                    while !Task.isCancelled {
                        try await Task.sleep(for: .milliseconds(16))
                        let now = ProcessInfo.processInfo.systemUptime
                        guard self?.tick(elapsed: min(0.04, now - previous)) == true else { return }
                        previous = now
                    }
                } catch { return }
            }
        }
        return false
    }

    private func tick(elapsed: TimeInterval) -> Bool {
        guard let window, window.isVisible, let scroll = enclosingScrollView,
            !isHiddenOrHasHiddenAncestor, NSEvent.pressedMouseButtons == 0
        else { stop(); return false }
        let point = scroll.convert(window.mouseLocationOutsideOfEventStream, from: nil)
        let current = RailMotion.velocity(x: point.x - scroll.bounds.minX, width: scroll.bounds.width, limit: limit)
        guard scroll.bounds.contains(point), abs(current) >= 12, current.sign == speed.sign
        else { stop(); return false }
        speed = current
        MouseActivity.lastMove = .distantPast
        remainder += elapsed * speed
        let step = remainder.rounded(.towardZero)
        if step == 0 { return true }
        remainder -= step
        guard RailMotion.advance(scroll, by: step) else { stop(); return false }
        return true
    }

    private func stop() {
        task?.cancel()
        task = nil
        speed = 0
        remainder = 0
    }
}
