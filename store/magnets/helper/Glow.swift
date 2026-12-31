import AppKit

// Two rounded lobes, then a single saddle. The neck opens briefly beyond its
// resting width when surface contact is made. Draw in top-left coordinates.
struct Contact {
    var moving: CGRect
    var target: CGRect
    let edge: JoinEdge
    var reach: CGFloat
    var siblings: [CGRect] = []
    var pulse: CGFloat = 0
    var strength: CGFloat = 0

    func outline() -> CGPath {
        let x = edge.across
        let a = edge.first ? moving : target, b = edge.first ? target : moving
        let left = (x ? a : a.transposed).insetBy(dx: -2, dy: -2)
        let right = (x ? b : b.transposed).insetBy(dx: -2, dy: -2)
        let lo = max(left.minY, right.minY), hi = min(left.maxY, right.maxY)
        let center = (lo + hi) / 2
        let gap = right.minX - left.maxX
        let t = strength
        let radius = min(18, min(left.height, right.height) * 0.12)
        func rim(_ r: CGRect) -> CGPath {
            CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
        }
        var shape = rim(left).union(rim(right))
        let half = max(0, min((hi - lo) / 2 - radius, (hi - lo) * (0.18 + t * 0.21 + pulse * 0.065)))
        if gap > 0 && half > 0 {
            let neck = CGMutablePath()
            let l = left.maxX, r = right.minX
            if t < 0.52 {
                let d = gap * 0.50 * pow(t / 0.52, 1.22)
                for (u, sign) in [(l, CGFloat(1)), (r, CGFloat(-1))] {
                    let tip = u + sign * d
                    neck.move(to: CGPoint(x: u - sign, y: center - half))
                    neck.addCurve(to: CGPoint(x: tip, y: center - half * 0.26),
                                  control1: CGPoint(x: u, y: center - half * 0.58),
                                  control2: CGPoint(x: tip, y: center - half * 0.62))
                    neck.addLine(to: CGPoint(x: tip, y: center + half * 0.26))
                    neck.addCurve(to: CGPoint(x: u - sign, y: center + half),
                                  control1: CGPoint(x: tip, y: center + half * 0.62),
                                  control2: CGPoint(x: u, y: center + half * 0.58))
                    neck.closeSubpath()
                }
            } else {
                let waist = min(half - min(half * 0.3, gap * 0.48), half * (0.26 + 0.58 * pow((t - 0.52) / 0.48, 0.38)))
                let mid = (l + r) / 2
                for sign: CGFloat in [-1, 1] {
                    let u = sign < 0 ? l - 1 : r + 1, v = sign < 0 ? r + 1 : l - 1
                    let y = center + half * sign, w = center + waist * sign
                    let start = CGPoint(x: u, y: y)
                    if sign < 0 { neck.move(to: start) } else { neck.addLine(to: start) }
                    neck.addCurve(to: CGPoint(x: mid, y: w), control1: CGPoint(x: u, y: w),
                                  control2: CGPoint(x: u + (mid - u) * 0.38, y: w))
                    neck.addCurve(to: CGPoint(x: v, y: y), control1: CGPoint(x: v + (mid - v) * 0.38, y: w),
                                  control2: CGPoint(x: v, y: w))
                }
                neck.closeSubpath()
            }
            shape = shape.union(neck)
        }
        var flip = CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0)
        return x ? shape : (shape.copy(using: &flip) ?? shape)
    }

}

// Keep the backing store stationary. Moving and resizing an NSPanel every frame
// used to stretch the previous frame of the glow over the new window positions.
final class Glow: NSObject {
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: true)
    private let gradient = CAGradientLayer()
    private let liquid = CAShapeLayer()
    private let rim = CAShapeLayer()
    private let tether = CAShapeLayer()
    private var last: Contact?
    private var strength: CGFloat = 0
    private var previous: CFTimeInterval = 0
    private var touched: CFTimeInterval?
    private var link: CADisplayLink?
    private var opacity: CGFloat = 0
    private var fading = false
    private var box = CGRect.zero
    var tint = NSColor(srgbRed: 0.92, green: 0.137, blue: 0.275, alpha: 1) {
        didSet { colors() }
    }

    override init() {
        super.init()
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.ignoresMouseEvents = true
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle, .transient]
        let view = NSView()
        view.wantsLayer = true
        panel.contentView = view
        liquid.fillRule = .evenOdd
        gradient.mask = liquid
        rim.fillColor = nil
        rim.lineWidth = 1.3
        rim.shadowOffset = .zero
        rim.shadowRadius = 7
        rim.shadowOpacity = 0.94
        view.layer?.addSublayer(gradient)
        view.layer?.addSublayer(rim)
        tether.shadowOffset = .zero
        tether.shadowRadius = 2
        tether.shadowOpacity = 0.32
        tether.lineWidth = 0.35
        view.layer?.addSublayer(tether)
        colors()
    }

    private func colors() {
        let highlight = tint.blended(withFraction: 0.38, of: .white) ?? tint
        gradient.colors = [tint.withAlphaComponent(0.9).cgColor, highlight.withAlphaComponent(0.82).cgColor]
        tether.fillColor = tint.withAlphaComponent(0.9).cgColor
        tether.strokeColor = highlight.cgColor
        tether.shadowColor = tint.cgColor
        rim.strokeColor = highlight.cgColor
        rim.shadowColor = tint.cgColor
    }

    func clearStretch() {
        guard tether.path != nil || (last == nil && panel.isVisible) else { return }
        tether.path = nil
        tether.shadowPath = nil
        panel.orderOut(nil)
    }

    func stretch(_ leader: CGRect, from home: CGRect, neighbors: [Int: CGRect],
                 frames: [Int: CGRect], gap: CGFloat, length: CGFloat) {
        guard length > 0.5 else { clearStretch(); return }
        pause()
        last = nil
        fading = false
        opacity = 0
        let path = CGMutablePath()
        for (id, other) in neighbors {
            guard let follower = frames[id] else { continue }
            for edge in JoinEdge.allCases {
                guard let seam = edge.distance(home, from: other), abs(seam - gap) < 2 else { continue }
                let pull = edge.tension(leader, from: follower, gap: gap)
                guard pull > 0 else { continue }
                let a = edge.across ? leader : leader.transposed
                let b = edge.across ? follower : follower.transposed
                let original = edge.across ? home : home.transposed
                let peer = edge.across ? other : other.transposed
                let center = (max(original.minY, peer.minY) + min(original.maxY, peer.maxY)) / 2
                let y = center + a.minY - original.minY
                let z = center + b.minY - peer.minY
                let x = edge.first ? a.maxX : a.minX
                let sign: CGFloat = edge.first ? 1 : -1
                let span = gap + pull
                let thin = WindowFollower.neck(at: length)
                let fade = min(1, pull / 10)
                // Keep attachment points stable. Each strand tapers from two
                // different drops to a fine, slightly bowed center.
                func strand(_ start: CGFloat, _ finish: CGFloat, _ bow: CGFloat,
                            _ weight: CGFloat, _ root: CGFloat, _ tip: CGFloat) {
                    let width = thin * weight * fade
                    let bend = bow * min(1, span / 70)
                    func point(_ t: CGFloat, _ side: CGFloat, _ radius: CGFloat) -> CGPoint {
                        let u = x + sign * span * t
                        let v = (y + start) * (1 - t) + (z + finish) * t
                            + bend * 4 * t * (1 - t) + side * radius
                        return edge.across ? CGPoint(x: u, y: v) : CGPoint(x: v, y: u)
                    }
                    let foot = min(0.18, 8 / span)
                    for side: CGFloat in [-1, 1] {
                        let forward = side < 0
                        let a: CGFloat = forward ? 0 : 1
                        let b: CGFloat = forward ? 1 : 0
                        let d = (b - a) * foot
                        let base = point(a, side, (forward ? root : tip) * fade)
                        if forward { path.move(to: base) } else { path.addLine(to: base) }
                        path.addCurve(to: point(a + d, side, width),
                                      control1: point(a, side, width * 1.5),
                                      control2: point(a + d * 0.4, side, width))
                        path.addQuadCurve(to: point(b - d, side, width),
                                          control: point(0.5, side, width))
                        path.addCurve(to: point(b, side, (forward ? tip : root) * fade),
                                      control1: point(b - d * 0.4, side, width),
                                      control2: point(b, side, width * 1.5))
                    }
                    path.closeSubpath()
                }
                strand(-12, -6, 3, 0.52, 2.5, 1.8)
                strand(-1, 1, -2, 1, 4.5, 3.2)
                strand(7, 14, -4, 0.42, 1.6, 2.7)
            }
        }
        guard !path.isEmpty else { clearStretch(); return }
        prepare(leader)
        var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: -box.minX, ty: box.maxY)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        rim.path = nil
        rim.shadowPath = nil
        liquid.path = nil
        tether.path = path.copy(using: &flip)
        tether.shadowPath = tether.path
        CATransaction.commit()
        panel.alphaValue = min(1, length / 16)
    }

    private func prepare(_ target: CGRect) {
        guard let main = NSScreen.screens.first else { return }
        let screen = NSScreen.screens.first { screen in
            screen.frame.contains(CGPoint(x: target.midX, y: main.frame.height - target.midY))
        } ?? main
        let frame = screen.frame
        if !panel.isVisible || frame != panel.frame {
            box = CGRect(x: frame.minX, y: main.frame.height - frame.maxY, width: frame.width, height: frame.height)
            panel.setFrame(frame, display: false)
            let local = CGRect(origin: .zero, size: frame.size)
            for layer in [gradient, liquid, rim, tether] {
                layer.frame = local
                layer.contentsScale = screen.backingScaleFactor
            }
            panel.alphaValue = 0
            panel.orderFrontRegardless()
        }
    }

    func show(_ c: Contact) {
        prepare(c.target)
        if last?.edge != c.edge { strength = 0; touched = nil }
        last = c
        fading = false
        animate()
    }

    func hide() {
        guard last != nil, !fading else { return }
        fading = true
        animate()
    }

    private func animate() {
        guard link == nil, let screen = panel.screen ?? NSScreen.screens.first else { return }
        previous = CACurrentMediaTime()
        let display = screen.displayLink(target: self, selector: #selector(step(_:)))
        link = display
        display.add(to: .main, forMode: .common)
    }

    private func pause() {
        link?.invalidate()
        link = nil
    }

    @objc private func step(_ display: CADisplayLink) {
        guard var c = last else { pause(); return }
        let now = display.targetTimestamp
        let dt = min(0.05, max(0, now - previous))
        previous = now
        if fading {
            opacity = max(0, opacity - dt / 0.24)
            panel.alphaValue = opacity * min(1, 0.18 + strength * 2.4)
            if opacity == 0 {
                panel.orderOut(nil)
                last = nil
                strength = 0
                touched = nil
                pause()
            }
            return
        }
        let distance = c.edge.distance(c.moving, from: c.target) ?? c.reach
        let goal = min(1, max(0, 1 - (distance - 4) / c.reach))
        // Give the lobes time to grow even when a window arrives sideways.
        strength += (goal - strength) * (1 - exp(-dt / 0.105))
        if strength >= 0.52 && touched == nil { touched = now }
        if strength < 0.49 { touched = nil }
        c.strength = strength
        if let touched {
            let time = now - touched
            c.pulse = sin(time * 21) * exp(-time * 4.8)
        }
        opacity = min(1, opacity + dt / 0.16)
        panel.alphaValue = opacity * min(1, 0.18 + strength * 2.4)
        var transform = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: -box.minX, ty: box.maxY)
        let path = CGMutablePath()
        path.addPath(c.outline())
        for member in c.siblings {
            path.addRoundedRect(in: member.insetBy(dx: -2, dy: -2), cornerWidth: 18, cornerHeight: 18)
        }
        let mask = CGMutablePath()
        mask.addPath(path)
        for rect in [c.moving, c.target] + c.siblings {
            mask.addRoundedRect(in: rect, cornerWidth: 16, cornerHeight: 16)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        rim.path = path.copy(using: &transform)
        rim.shadowPath = rim.path?.copy(strokingWithWidth: 3, lineCap: .round, lineJoin: .round, miterLimit: 2)
        liquid.path = mask.copy(using: &transform)
        CATransaction.commit()
        if abs(strength - goal) < 0.001 && opacity == 1 && now - (touched ?? 0) > 0.9 { pause() }
    }
}
