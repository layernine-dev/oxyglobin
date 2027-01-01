import CoreGraphics
import Foundation

// All geometry is in points, with the origin at the top left of the primary display.
enum JoinEdge: CaseIterable {
    case left, right, top, bottom
    var across: Bool { self == .left || self == .right }
    var first: Bool { self == .left || self == .top }

    func distance(_ moving: CGRect, from target: CGRect) -> CGFloat? {
        let a = across ? moving : moving.transposed
        let b = across ? target : target.transposed
        let shared = min(a.maxY, b.maxY) - max(a.minY, b.minY)
        guard shared >= min(100, min(a.height, b.height) * 0.45) else { return nil }
        return first ? b.minX - a.maxX : a.minX - b.maxX
    }

    // Use the original seam normal even when the windows cross completely.
    // Only tension opens a connection. Compression and sideways sliding do not.
    func tension(_ moving: CGRect, from target: CGRect, gap: CGFloat) -> CGFloat {
        let a = across ? moving : moving.transposed
        let b = across ? target : target.transposed
        let separation = first ? b.minX - a.maxX : a.minX - b.maxX
        return max(0, separation - gap)
    }

    // Grow a free window outwards. When adding to a group, split just the touched leaf.
    func extending(_ target: CGRect, with moving: CGRect, gap: CGFloat, on screen: CGRect) -> CGRect {
        let a = across ? moving : moving.transposed
        let b = across ? target : target.transposed
        let bounds = across ? screen : screen.transposed
        let width = min(bounds.width, b.width + gap + a.width)
        let x = max(bounds.minX, min(bounds.maxX - width, first ? b.maxX - width : b.minX))
        let result = CGRect(x: x, y: b.minY, width: width, height: b.height)
        return across ? result : result.transposed
    }
}

extension CGRect {
    var transposed: CGRect { CGRect(x: minY, y: minX, width: height, height: width) }
    func near(_ other: CGRect, tolerance: CGFloat = 2) -> Bool {
        abs(minX - other.minX) <= tolerance && abs(minY - other.minY) <= tolerance &&
        abs(width - other.width) <= tolerance && abs(height - other.height) <= tolerance
    }
}

indirect enum WindowLayout {
    case window(Int)
    case split(across: Bool, fraction: CGFloat, WindowLayout, WindowLayout)

    var ids: [Int] {
        switch self {
        case .window(let id): return [id]
        case .split(_, _, let a, let b): return a.ids + b.ids
        }
    }

    enum Arrangement {
        case columns, rows, mainStack, bento
    }

    // Keep the leaf order stable when switching back and forth. The last
    // window gets the full right column in Bento, the first the left in Main.
    var arrangements: [Arrangement] {
        switch ids.count {
        case 0, 1: return []
        case 2: return [.columns, .rows]
        default: return [.columns, .mainStack, .bento]
        }
    }

    func arranged(_ style: Arrangement) -> Self {
        func line(_ keys: ArraySlice<Int>, across: Bool) -> WindowLayout {
            if keys.count == 1 { return .window(keys[keys.startIndex]) }
            let half = keys.count / 2
            return .split(across: across, fraction: CGFloat(half) / CGFloat(keys.count),
                          line(keys.prefix(half), across: across), line(keys.dropFirst(half), across: across))
        }
        let keys = ids[...]
        guard keys.count > 1 else { return self }
        switch style {
        case .columns, .rows: return line(keys, across: style == .columns)
        case .mainStack:
            return .split(across: true, fraction: 0.65, .window(keys.first!), line(keys.dropFirst(), across: false))
        case .bento:
            return .split(across: true, fraction: 0.6, line(keys.dropLast(), across: false), .window(keys.last!))
        }
    }

    func sameSplits(as other: Self) -> Bool {
        switch (self, other) {
        case (.window(let a), .window(let b)): return a == b
        case let (.split(x, _, a, b), .split(y, _, c, d)):
            return x == y && a.sameSplits(as: c) && b.sameSplits(as: d)
        default: return false
        }
    }

    func replacing(_ id: Int, with new: Self?) -> Self? {
        switch self {
        case .window(let key): return key == id ? new : self
        case let .split(x, f, a, b):
            let left = a.replacing(id, with: new), right = b.replacing(id, with: new)
            guard let left, let right else { return left ?? right }
            return .split(across: x, fraction: f, left, right)
        }
    }

    func minimum(_ sizes: [Int: CGSize], gap: CGFloat) -> CGSize {
        switch self {
        case .window(let id): return sizes[id] ?? CGSize(width: 160, height: 100)
        case let .split(x, _, a, b):
            let l = a.minimum(sizes, gap: gap), r = b.minimum(sizes, gap: gap)
            return CGSize(width: x ? l.width + gap + r.width : max(l.width, r.width),
                          height: x ? max(l.height, r.height) : l.height + gap + r.height)
        }
    }

    // A native resize changes one or two of the leaf's edges. Route each change
    // to the nearest enclosing split that owns that edge, leaving other ratios alone.
    func resized(_ id: Int, from old: CGRect, to new: CGRect, in box: inout CGRect, gap: CGFloat) -> Self {
        var result = self
        for (edge, delta) in [(JoinEdge.left, new.minX - old.minX), (.right, new.maxX - old.maxX),
                              (.top, new.minY - old.minY), (.bottom, new.maxY - old.maxY)] where abs(delta) > 0.5 {
            if let changed = result.moving(id, edge, delta, box.size, gap) {
                result = changed
            } else {
                if edge == .left { box.origin.x += delta }
                if edge == .top { box.origin.y += delta }
                if edge.across { box.size.width += edge.first ? -delta : delta }
                else { box.size.height += edge.first ? -delta : delta }
            }
        }
        return result
    }

    private func moving(_ id: Int, _ edge: JoinEdge, _ delta: CGFloat, _ size: CGSize, _ gap: CGFloat) -> Self? {
        guard case let .split(x, f, a, b) = self else { return nil }
        let first = a.ids.contains(id)
        let span = max(1, (x ? size.width : size.height) - gap)
        var child = size
        if x { child.width = span * (first ? f : 1 - f) }
        else { child.height = span * (first ? f : 1 - f) }
        if let inside = (first ? a : b).moving(id, edge, delta, child, gap) {
            return .split(across: x, fraction: f, first ? inside : a, first ? b : inside)
        }
        guard x == edge.across, first != edge.first else { return nil }
        return .split(across: x, fraction: min(1, max(0, f + delta / span)), a, b)
    }

    func frames(in box: CGRect, gap: CGFloat, sizes: [Int: CGSize]) -> [Int: CGRect]? {
        let needed = minimum(sizes, gap: gap)
        guard box.width >= needed.width, box.height >= needed.height else { return nil }
        switch self {
        case .window(let id): return [id: box]
        case let .split(x, f, a, b):
            let l = a.minimum(sizes, gap: gap), r = b.minimum(sizes, gap: gap)
            let span = (x ? box.width : box.height) - gap
            let length = max(x ? l.width : l.height, min((span * f).rounded(), span - (x ? r.width : r.height)))
            let edge: CGRectEdge = x ? .minXEdge : .minYEdge
            let (left, rest) = box.divided(atDistance: length, from: edge)
            let right = rest.divided(atDistance: gap, from: edge).remainder
            guard let one = a.frames(in: left, gap: gap, sizes: sizes),
                  let two = b.frames(in: right, gap: gap, sizes: sizes) else { return nil }
            return one.merging(two) { a, _ in a }
        }
    }
}

// A group and a single window have the same contract with the desktop.
// The home frame always comes from a human gesture, never the previous focus animation.
struct FloatingUnit {
    var home: CGRect
    var minimum: CGSize
    var content: CGSize?
    var manual = false

    func focused(on screen: CGRect, margin: CGFloat, strip: CGFloat) -> CGRect {
        guard !manual else { return home }
        let safe = screen.insetBy(dx: margin, dy: margin)
        let limit = CGSize(width: safe.width - strip, height: safe.height - 28)
        guard minimum.width <= limit.width, minimum.height <= limit.height else { return home }
        let wish = content ?? home.size
        // Grow toward the measured extent. Preserve the chosen proportions on
        // overflow, and avoid using the whole display for an unbounded document.
        let ratio = home.width / max(1, home.height)
        let w = min(limit.width, max(minimum.width, wish.width))
        let h = min(limit.height, max(minimum.height, wish.height))
        let width = min(limit.width, max(w, min(h * ratio, w * 1.18)))
        let height = min(limit.height, max(h, min(w / ratio, h * 1.18)))
        return CGRect(x: max(safe.minX, min(home.minX, safe.maxX - width)),
                      y: max(safe.minY, min(home.minY, safe.maxY - height)),
                      width: width, height: height).integral
    }

    // Subtract the union of foreground frames from the title strip. A sliver
    // left by each of two windows separately need not be visible behind both.
    func reachable(behind covers: [CGRect], on screen: CGRect, strip: CGFloat) -> CGRect {
        func visible(_ rect: CGRect) -> Bool {
            let bar = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 26).intersection(screen)
            guard !bar.isNull, bar.height >= 20 else { return false }
            var x = bar.minX
            for cover in covers.sorted(by: { $0.minX < $1.minX }) where cover.intersects(bar) {
                if cover.minX - x >= strip { return true }
                x = max(x, cover.maxX)
            }
            return bar.maxX - x >= strip
        }
        if visible(home) { return home }
        var best = home
        var distance = CGFloat.infinity
        func consider(_ candidate: CGRect) {
            let cost = abs(candidate.minX - home.minX) + abs(candidate.minY - home.minY)
            if cost < distance, screen.contains(candidate), visible(candidate) {
                best = candidate
                distance = cost
            }
        }
        for r in covers {
            consider(home.offsetBy(dx: r.minX - strip - home.minX, dy: 0))
            consider(home.offsetBy(dx: r.maxX + strip - home.maxX, dy: 0))
            consider(home.offsetBy(dx: 0, dy: r.minY - 26 - home.minY))
            consider(home.offsetBy(dx: 0, dy: r.maxY - home.minY))
        }
        return best
    }
}

extension JoinEdge {
    // At an outside seam share the displacement between the incoming window
    // and the old one. An interior seam cannot push through a neighbouring leaf.
    func accommodating(_ incoming: CGRect, at leaf: CGRect, in box: CGRect, screen: CGRect,
                       gap: CGFloat, margin: CGFloat) -> CGRect {
        let r = across ? box : box.transposed
        let child = across ? leaf : leaf.transposed
        let bounds = across ? screen : screen.transposed
        let room = first ? r.minX - bounds.minX : bounds.maxX - r.maxX
        let outside = first ? child.minX - r.minX : r.maxX - child.maxX
        guard abs(outside) < 2 else { return box }
        let extent = across ? incoming.width : incoming.height
        let extra = max(0, min(room - margin, (extent * 0.62 + gap).rounded()))
        let expanded = CGRect(x: r.minX - (first ? extra : 0), y: r.minY, width: r.width + extra, height: r.height)
        return across ? expanded : expanded.transposed
    }
}

extension CGRect {
    func interpolated(to other: CGRect, progress: CGFloat) -> CGRect {
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { (a + (b - a) * progress).rounded() }
        let x = mix(minX, other.minX), y = mix(minY, other.minY)
        return CGRect(x: x, y: y, width: mix(maxX, other.maxX) - x, height: mix(maxY, other.maxY) - y)
    }
}

// Exact critically damped response for a constant target over one display interval.
// Keep fractional points and velocity between frames, including direction changes.
struct WindowFollower {
    var offset = CGPoint.zero
    private var speed = CGPoint.zero

    mutating func advance(toward target: CGPoint, seconds: CGFloat) -> Bool {
        let dt = min(0.08, max(0, seconds))
        let rate: CGFloat = 17
        let decay = exp(-rate * dt)
        func step(_ x: CGFloat, _ v: CGFloat, _ goal: CGFloat) -> (CGFloat, CGFloat) {
            let error = x - goal
            let impulse = (v + rate * error) * dt
            return (goal + (error + impulse) * decay, (v - rate * impulse) * decay)
        }
        (offset.x, speed.x) = step(offset.x, speed.x, target.x)
        (offset.y, speed.y) = step(offset.y, speed.y, target.y)
        if hypot(offset.x - target.x, offset.y - target.y) < 0.5 && hypot(speed.x, speed.y) < 9 {
            offset = target
            speed = .zero
            return true
        }
        return false
    }

    static func neck(at stretch: CGFloat) -> CGFloat { 0.45 + 1.15 / (1 + stretch / 32) }
}
