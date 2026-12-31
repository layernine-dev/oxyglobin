import AppKit

// Display callbacks exist only while something is moving. Sample the curve at
// presentation time and write changed attributes only. A stalled app must not
// cause a backlog of obsolete positions to be replayed.
final class Motion: NSObject {
    private var link: CADisplayLink?
    private var draw: ((CGFloat) -> Void)?
    private var finish: (() -> Void)?
    private var start: CFTimeInterval = 0
    private var duration: CFTimeInterval = 0
    var running: Bool { link != nil }

    func run(on rect: CGRect, seconds: Double, frame: @escaping (CGFloat) -> Void, end: @escaping () -> Void) {
        stop()
        guard let screen = NSScreen.screens.first(where: { screen in
            let y = (NSScreen.screens.first?.frame.height ?? 0) - rect.midY
            return screen.frame.contains(CGPoint(x: rect.midX, y: y))
        }) ?? NSScreen.screens.first else { frame(1); end(); return }
        duration = seconds
        draw = frame
        finish = end
        start = CACurrentMediaTime()
        let display = screen.displayLink(target: self, selector: #selector(step(_:)))
        link = display
        display.add(to: .main, forMode: .common)
    }

    @objc private func step(_ display: CADisplayLink) {
        let t = min(1, max(0, (display.targetTimestamp - start) / duration))
        // Quintic ease with zero velocity and acceleration at both ends.
        draw?(t * t * t * (10 + t * (6 * t - 15)))
        if t >= 1 { complete() }
    }

    func stop() {
        link?.invalidate()
        link = nil
        draw = nil
        finish = nil
    }

    func complete() {
        let action = finish
        stop()
        action?()
    }
}

final class FrameChange {
    let element: AXUIElement
    let from: CGRect
    let to: CGRect
    private var last: CGRect

    init(_ element: AXUIElement, _ from: CGRect, _ to: CGRect) {
        self.element = element
        self.from = from
        self.to = to
        last = from
    }

    @discardableResult
    func advance(_ progress: CGFloat) -> CGRect {
        let next = from.interpolated(to: to, progress: progress)
        if next != last { element.place(next, from: last); last = next }
        return next
    }
}
