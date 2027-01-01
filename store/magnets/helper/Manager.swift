import AppKit

func notify(_ text: String) {
    FileHandle.standardOutput.write(Data((text + "\n").utf8))
}

private final class Drag {
    let source: Surface
    let window: AXUIElement
    let candidates: [Surface]
    var group: Group?
    let initial: WindowLayout?
    let bounds: CGRect?
    let before: [Int: CGRect]
    var last: [Int: CGRect] = [:]

    func apply(_ frames: [Int: CGRect], except skip: Int? = nil) {
        for (id, frame) in frames where id != skip {
            guard let window = group?.windows[id], let current = last[id], current != frame else { continue }
            window.place(frame, from: current)
            last[id] = frame
        }
    }
    var contact: (Surface, Contact)?
    var since = CACurrentMediaTime()
    var divider: (JoinEdge, CGPoint)?
    var follower = WindowFollower()
    var target = CGPoint.zero
    var released = false
    var moved = false
    var detached = false

    init(_ source: Surface, _ window: AXUIElement, _ list: [Surface], _ group: Group?) {
        self.source = source
        self.window = window
        self.candidates = list.filter { $0.id != source.id }
        self.group = group
        initial = group?.tree
        bounds = group?.box
        before = group?.actual ?? [:]
        last = before
    }
}

final class Manager: NSObject {
    private let glow = Glow()
    private let picker = Picker()
    private var hover: Any?
    private var groups: [Group] = [] {
        didSet {
            if groups.isEmpty {
                picker.hide()
                if let hover { NSEvent.removeMonitor(hover); self.hover = nil }
            } else if hover == nil {
                hover = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] event in
                    guard let self, self.drag == nil, self.following == nil,
                          let point = event.cgEvent?.location else { return }
                    self.picker.track(point, groups: self.groups, tint: self.glow.tint, moving: self.transition.running)
                }
            }
        }
    }
    private var drag: Drag?
    private var monitor: Any?
    private var reach: CGFloat = 64
    private let adaptive = Adaptive()
    private var focused: Int?
    private let transition = Motion()

    private var following: Drag?
    private var link: CADisplayLink?
    private var previous: CFTimeInterval = 0

    private func follow(_ d: Drag, _ rect: CGRect) {
        d.target = CGPoint(x: rect.minX - d.source.rect.minX, y: rect.minY - d.source.rect.minY)
        following = d
        guard link == nil, let main = NSScreen.screens.first else { return }
        let point = CGPoint(x: rect.midX, y: main.frame.height - rect.midY)
        let screen = NSScreen.screens.first { $0.frame.contains(point) } ?? main
        previous = CACurrentMediaTime()
        let display = screen.displayLink(target: self, selector: #selector(step(_:)))
        link = display
        display.add(to: .main, forMode: .common)
    }

    private func stopFollowing(settle: Bool) {
        link?.invalidate()
        link = nil
        guard let d = following else { return }
        following = nil
        glow.clearStretch()
        if settle, let g = d.group, let box = d.bounds {
            g.box = box.offsetBy(dx: d.target.x, dy: d.target.y)
            if g.settle() { g.home = g.box; g.manual = true }
            else { g.box = box; g.apply(d.before) }
        }
    }

    @objc private func step(_ display: CADisplayLink) {
        guard let d = following, let g = d.group else { stopFollowing(settle: false); return }
        let done = d.follower.advance(toward: d.target, seconds: display.targetTimestamp - previous)
        previous = display.targetTimestamp
        let offset = d.follower.offset
        let frames = d.before.mapValues { $0.offsetBy(dx: offset.x.rounded(), dy: offset.y.rounded()) }
        d.apply(frames, except: d.source.id)
        let leader = d.source.rect.offsetBy(dx: d.target.x, dy: d.target.y)
        let stretch = hypot(d.target.x - offset.x, d.target.y - offset.y)
        glow.stretch(leader, from: d.source.rect, neighbors: d.before.filter { $0.key != d.source.id },
                     frames: frames, gap: g.gap, length: stretch)
        if done {
            if d.released { stopFollowing(settle: true) }
            else { link?.invalidate(); link = nil }
        }
    }

    private var pending: Surface?
    private var observer: AXObserver?
    private var observedPID: pid_t?
    private var pendingFocus: DispatchWorkItem?

    // Switching documents within one app does not activate the application again.
    private func observeFront() {
        let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
        guard pid != observedPID else { return }
        if let observer { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes) }
        observedPID = nil
        observer = nil
        guard let pid, let surface = Surface.visible().first(where: { $0.pid == pid }),
              surface.allowed(prompt: false) else { return }
        var result: AXObserver?
        let callback: AXObserverCallback = { _, _, _, info in
            guard let info else { return }
            Unmanaged<Manager>.fromOpaque(info).takeUnretainedValue().scheduleFocus()
        }
        guard AXObserverCreate(pid, callback, &result) == .success, let result else { return }
        let app = AXUIElementCreateApplication(pid)
        for event in [kAXFocusedWindowChangedNotification, kAXWindowCreatedNotification, kAXUIElementDestroyedNotification] {
            AXObserverAddNotification(result, app, event as CFString, Unmanaged.passUnretained(self).toOpaque())
        }
        observer = result
        observedPID = pid
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(result), .commonModes)
    }

    private func scheduleFocus(retry: Bool = true) {
        guard adaptive.enabled || !groups.isEmpty else { return }
        pendingFocus?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.drag == nil, self.following == nil, !self.transition.running, NSEvent.pressedMouseButtons == 0 else { return }
            self.observeFront()
            let list = Surface.visible()
            if retry && (self.observedPID == nil || list.first?.pid != self.observedPID) {
                self.scheduleFocus(retry: false)
                return
            }
            if retry && self.adaptive.enabled && list.first?.id != self.focused,
               let front = list.first, front.allowed(prompt: false), front.resolve() == nil {
                self.scheduleFocus(retry: false)
                return
            }
            self.focus(list)
        }
        pendingFocus = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (retry ? 0.12 : 0.42), execute: work)
    }

    private func arrange(_ group: Group, _ style: WindowLayout.Arrangement) {
        transition.complete()
        adaptive.interrupt()
        let visible = Surface.visible()
        guard groups.contains(where: { $0 === group }), !group.hidden,
              let front = visible.first, group.windows[front.id] != nil,
              group.tree.ids.allSatisfy(Set(visible.map(\.id)).contains)
        else { picker.hide(); return }
        let old = group.tree
        let layout = old.arranged(style)
        let before = group.actual
        guard before.count == group.windows.count,
              let frames = layout.frames(in: group.box, gap: group.gap, sizes: group.minimum)
        else { picker.refresh(group); return }
        let changes = layout.ids.compactMap { id -> FrameChange? in
            guard let window = group.windows[id], let from = before[id], let to = frames[id] else { return nil }
            return FrameChange(window, from, to)
        }
        group.tree = layout
        picker.refresh(group)
        transition.run(on: group.box, seconds: 0.48) { progress in
            for change in changes { change.advance(progress) }
        } end: { [weak self] in
            if group.settle() {
                group.home = group.box
                group.manual = true
                group.measureContent()
            } else {
                group.tree = old
                group.apply(before)
                notify("These windows could not fit this layout")
            }
            self?.picker.refresh(group)
        }
    }

    private func start() {
        guard monitor == nil else { return }
        picker.choose = { [weak self] in self?.arrange($0, $1) }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) {
            [weak self] event in
            guard let self else { return }
            switch event.type {
            case .leftMouseDown:
                if let p = event.cgEvent?.location { self.down(p) }
            case .leftMouseDragged: self.update(event.modifierFlags.contains(.option), event.cgEvent?.location)
            case .leftMouseUp: self.up(event.modifierFlags.contains(.option), event.cgEvent?.location)
            default: break
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil, queue: .main) { [weak self] _ in
            self?.scheduleFocus(retry: false)
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
            object: nil, queue: .main) { [weak self] _ in
            self?.scheduleFocus()
        }
    }

    func command(_ line: String) {
        let words = line.split(separator: " ")
        if words.first == "settings", words.count == 6, let rgb = UInt32(words[1], radix: 16),
           let distance = Double(words[2]) {
            glow.tint = NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                                       blue: CGFloat(rgb & 255) / 255, alpha: 1)
            reach = distance
            let margin = Double(words[4]) ?? 16
            let strip = Double(words[5]) ?? 72
            let changed = margin != adaptive.margin || strip != adaptive.strip
            adaptive.margin = margin
            adaptive.strip = strip
            let enabled = words[3] == "on"
            if enabled != adaptive.enabled || (enabled && changed) {
                adaptive.enabled = enabled
                focused = nil
                if drag == nil { observeFront(); focus(Surface.visible()) }
            }
            return
        }
        start()
        guard monitor != nil else { return }
        if line == "minimize" { picker.hide(); transition.complete(); stopFollowing(settle: true) }
        switch line {
        case "start": notify("Magnetic Windows is on")
        case "minimize":
            guard let g = group(focused ?? -1) ?? group(Surface.visible().first?.id ?? -1)
            else { notify("Focus a window group first"); return }
            g.minimize(true)
        case "restore":
            guard let g = groups.last(where: { $0.hidden }) else { notify("No minimized group"); return }
            g.minimize(false)
            _ = g.settle()
        default: break
        }
    }

    private func group(_ id: Int) -> Group? { groups.first { $0.windows[id] != nil } }

    private func remove(_ id: Int, from g: Group) {
        picker.hide()
        g.windows[id] = nil
        g.minimum[id] = nil
        if let tree = g.tree.replacing(id, with: nil), g.windows.count > 1 {
            g.tree = tree
            _ = g.settle()
            g.measureContent()
        } else {
            groups.removeAll { $0 === g }
        }
    }

    private func down(_ point: CGPoint) {
        picker.hide()
        stopFollowing(settle: true)
        transition.complete()
        adaptive.interrupt()
        drag = nil
        pending = nil
        glow.hide()
        let list = Surface.visible()
        prune(list)
        guard let source = list.first(where: { $0.rect.insetBy(dx: -4, dy: -4).contains(point) }) else { return }
        let g = group(source.id)
        // Do not query another process for ordinary clicks inside its content.
        guard g != nil || point.y < source.rect.minY + 84 || !source.rect.insetBy(dx: 8, dy: 8).contains(point) else { return }
        guard source.allowed(prompt: false) else { pending = source; return }
        guard let w = g?.windows[source.id] ?? source.resolve() else { return }
        let d = Drag(source, w, list, g)
        drag = d
        guard let g else { return }
        // AppKit doesn't always start a native resize in the gap between two windows.
        // Lock to one shared edge for the entire gesture, even if the pointer crosses it.
        for (id, other) in d.before where id != source.id {
            for edge in JoinEdge.allCases {
                let a = edge.across ? source.rect : source.rect.transposed
                let b = edge.across ? other : other.transposed
                let x = edge.across ? point.x : point.y
                let y = edge.across ? point.y : point.x
                let lo = edge.first ? b.maxX : a.maxX
                let hi = edge.first ? a.minX : b.minX
                if abs(hi - lo - g.gap) <= 2, x >= lo - 2, x <= hi + 2,
                   y > max(a.minY, b.minY) + 6, y < min(a.maxY, b.maxY) - 6 {
                    d.divider = (edge, point)
                    return
                }
            }
        }
    }

    private func update(_ option: Bool, _ point: CGPoint?) {
        if let source = pending {
            pending = nil
            // Only request control after a real window move, never a click or text selection.
            if let current = Surface.visible().first(where: { $0.id == source.id }),
               !current.rect.near(source.rect) { _ = current.allowed(prompt: true) }
            else { pending = source }
            return
        }
        guard let d = drag, let rect = d.window.frame else { return }
        let old = d.source.rect
        if let (edge, start) = d.divider, let point, let g = d.group,
           let tree = d.initial, var box = d.bounds {
            let delta = edge.across ? point.x - start.x : point.y - start.y
            guard d.moved || abs(delta) >= 2 else { return }
            d.moved = true
            var next = old
            if edge == .left { next.origin.x += delta }
            if edge == .top { next.origin.y += delta }
            if edge.across { next.size.width += edge.first ? -delta : delta }
            else { next.size.height += edge.first ? -delta : delta }
            guard next.size.width > 0, next.size.height > 0 else { return }
            g.tree = tree.resized(d.source.id, from: old, to: next, in: &box, gap: g.gap)
            if let frames = g.tree.frames(in: box, gap: g.gap, sizes: g.minimum) { d.apply(frames) }
            return
        }
        if !d.moved {
            guard !rect.near(old, tolerance: 1) else { return }
            d.moved = true
            notify("settings")
        }
        if option, let g = d.group {
            stopFollowing(settle: false)
            if let box = d.bounds { g.box = box.offsetBy(dx: d.follower.offset.x.rounded(), dy: d.follower.offset.y.rounded()); g.home = g.box }
            remove(d.source.id, from: g)
            d.group = nil
            d.detached = true
        }
        if let g = d.group, let tree = d.initial, var box = d.bounds {
            if rect.size == old.size {
                follow(d, rect)
                return
            } else {
                stopFollowing(settle: false)
                g.tree = tree.resized(d.source.id, from: old, to: rect, in: &box, gap: g.gap)
            }
            guard let frames = g.tree.frames(in: box, gap: g.gap, sizes: g.minimum) else { return }
            g.box = box
            d.apply(frames, except: d.source.id)
            return
        }
        if d.detached && option {
            // The old seam stretches on the way out. Never rejoin during this drag.
            for (id, other) in d.before where id != d.source.id {
                for edge in JoinEdge.allCases {
                    guard let original = edge.distance(old, from: other), abs(original - 7) < 3,
                          let gap = edge.distance(rect, from: other), gap > 0, gap < reach else { continue }
                    glow.show(Contact(moving: rect, target: other, edge: edge, reach: reach))
                    return
                }
            }
        }
        guard !option, !d.detached, rect.size == old.size else {
            d.contact = nil
            glow.hide()
            return
        }
        var best: (Surface, Contact)?
        var nearest = reach
        guard let screen = display(for: rect) else { d.contact = nil; glow.hide(); return }
        for (index, other) in d.candidates.enumerated() {
            guard screen.contains(CGPoint(x: other.rect.midX, y: other.rect.midY)) else { continue }
            for edge in JoinEdge.allCases {
                guard let gap = edge.distance(rect, from: other.rect), gap >= -10, abs(gap) < nearest else { continue }
                // Only join an exposed edge. A closer but covered window can be
                // behind the entire workspace, even on the current Space.
                let a = edge.across ? rect : rect.transposed
                let b = edge.across ? other.rect : other.rect.transposed
                let x = edge.first ? b.minX + 3 : b.maxX - 3
                let y = (max(a.minY, b.minY) + min(a.maxY, b.maxY)) / 2
                let hit = edge.across ? CGPoint(x: x, y: y) : CGPoint(x: y, y: x)
                if d.candidates.prefix(index).contains(where: { $0.rect.contains(hit) }) { continue }
                nearest = abs(gap)
                best = (other, Contact(moving: rect, target: other.rect, edge: edge, reach: reach))
            }
        }
        if d.contact?.0.id != best?.0.id || d.contact?.1.edge != best?.1.edge { d.since = CACurrentMediaTime() }
        if let target = best?.0, let existing = group(target.id) {
            best?.1.siblings = d.candidates.filter { $0.id != target.id && existing.windows[$0.id] != nil }.map(\.rect)
        }
        d.contact = best
        if let best { glow.show(best.1) } else { glow.hide() }
    }

    private func up(_ option: Bool, _ point: CGPoint?) {
        defer { drag = nil; pending = nil }
        guard let d = drag else {
            if adaptive.enabled || !groups.isEmpty { focus(Surface.visible()) }
            return
        }
        update(option, point)
        guard d.moved else { focus(Surface.visible()); return }
        if following === d {
            d.released = true
            focused = d.source.id
            if link == nil { stopFollowing(settle: true) }
            return
        }
        if let g = d.group {
            if g.settle() { g.home = g.box; g.manual = true }
            else {
                g.tree = d.initial!
                g.box = d.bounds!
                g.apply(d.before)
            }
            return
        }
        focused = d.source.id
        if let frame = d.window.frame { adaptive.remember(d.source.id, frame) }
        guard let (target, contact) = d.contact, CACurrentMediaTime() - d.since >= 0.09,
              let separation = contact.edge.distance(contact.moving, from: contact.target),
              separation <= reach * 0.48 + 4,
              let screen = display(for: contact.target),
              target.allowed(prompt: true),
              let other = group(target.id)?.windows[target.id] ?? target.resolve(),
              other.frame?.near(contact.target) == true else { glow.hide(); return }
        let existing = group(target.id)
        let edge = contact.edge, a = d.source.id, b = target.id
        let box = existing.map {
            edge.accommodating(contact.moving, at: contact.target, in: $0.box, screen: screen, gap: $0.gap, margin: adaptive.margin)
        } ?? edge.extending(contact.target, with: contact.moving, gap: 7, on: screen)
        let fraction: CGFloat
        if let existing {
            let ideal = d.window.preferredSize(in: contact.moving) ?? contact.moving.size
            let leaf = existing.tree.frames(in: box, gap: existing.gap, sizes: existing.minimum)?[b] ?? target.rect
            let share = (edge.across ? ideal.width : ideal.height) / max(1, (edge.across ? leaf.width : leaf.height) - existing.gap)
            let incoming = max(0.32, min(0.55, share))
            fraction = edge.first ? incoming : 1 - incoming
        }
        else {
            let length = edge.across ? box.width : box.height
            let kept = edge.across ? target.rect.width : target.rect.height
            let share = min(0.75, kept / (length - 7))
            fraction = edge.first ? 1 - share : share
        }
        let pair = WindowLayout.split(across: edge.across, fraction: fraction,
                                       .window(edge.first ? a : b), .window(edge.first ? b : a))
        let tree = existing?.tree.replacing(b, with: pair) ?? pair
        var members = existing?.windows ?? [b: other]
        members[a] = d.window
        let g = Group(tree, box, members)
        g.minimum = existing?.minimum ?? [:]
        let before = g.actual
        guard before.count == members.count, let after = tree.frames(in: box, gap: g.gap, sizes: g.minimum)
        else { glow.hide(); notify("Not enough space to join these windows"); return }
        var changes = [Int: FrameChange]()
        for (id, goal) in after {
            if let w = members[id], let current = before[id] {
                changes[id] = FrameChange(w, current, goal)
            }
        }
        let order = tree.ids.filter { $0 != a } + [a]
        transition.run(on: box, seconds: existing == nil ? 0.47 : 0.62) { [weak self] f in
            guard let self else { return }
            var frames = before
            for id in order { frames[id] = changes[id]?.advance(f) }
            if let left = frames[a], let right = frames[b] {
                let siblings = order.compactMap { $0 == a || $0 == b ? nil : frames[$0] }
                self.glow.show(Contact(moving: left, target: right, edge: edge, reach: self.reach, siblings: siblings))
            }
        } end: { [weak self] in
            guard let self else { return }
            self.glow.hide()
            if g.settle() {
                self.groups.removeAll { $0 === existing }
                self.groups.append(g)
                self.adaptive.joined(tree.ids)
                g.measureContent()
                self.observeFront()
                self.focused = a
            } else {
                g.apply(before)
                notify("These windows could not fit together")
            }
        }
    }

    private func prune(_ list: [Surface]) {
        let visibleIDs = Set(list.map(\.id))
        for g in groups where !g.hidden {
            for (id, w) in g.windows where !visibleIDs.contains(id) && w.attribute(kAXRoleAttribute) == nil {
                remove(id, from: g)
                focused = nil
            }
        }
    }

    private func focus(_ list: [Surface]) {
        prune(list)
        // An activation can arrive between mouse-down and the picker action.
        // Dismiss only when focus actually leaves the group.
        picker.focusChanged(to: list.first?.id)
        guard let front = list.first, front.id != focused else { return }
        focused = front.id
        let active = group(front.id)
        let visible = Set(list.map(\.id))
        // Raising already-frontmost siblings can steal an in-progress native drag.
        if let active, active.tree.ids.allSatisfy(visible.contains),
           !list.prefix(active.windows.count).allSatisfy({ active.windows[$0.id] != nil }) {
            for (id, w) in active.windows where id != front.id { w.raise() }
            active.windows[front.id]?.raise()
        }
        adaptive.arrange(list, groups: groups, active: active)
    }
}

@main
struct Magnets {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let manager = Manager()
        DispatchQueue.global().async {
            while let line = readLine() { DispatchQueue.main.async { manager.command(line) } }
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
        app.run()
    }
}
