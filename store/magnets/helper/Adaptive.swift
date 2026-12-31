import AppKit

// Reconcile focus changes against manual frames. One entry per native window,
// including windows that have not joined a group.
final class Adaptive {
    private struct Entry {
        let window: AXUIElement
        var unit: FloatingUnit
        var last: CGRect
    }
    private var entries: [Int: Entry] = [:]
    private var manual: [Int: CGRect] = [:]
    private let motion = Motion()
    var enabled = false
    var strip: CGFloat = 72
    var margin: CGFloat = 16

    func interrupt() { motion.complete() }

    func remember(_ id: Int, _ frame: CGRect) {
        entries[id] = nil
        manual[id] = frame
    }

    func joined(_ ids: [Int]) {
        for id in ids { entries[id] = nil; manual[id] = nil }
    }

    func arrange(_ list: [Surface], groups: [Group], active: Group?) {
        guard let front = list.first, let screen = display(for: front.rect) else { return }
        interrupt()
        let visible = Set(list.map(\.id))
        var seen = Set<Int>()
        var covers = [CGRect]()
        var changes = [FrameChange]()
        var moved = [(Group, CGRect, CGRect)]()
        var singles = [Int]()
        // Only operate on this display, in front-to-back order. A full desktop
        // backdrop marks the end of the visible workspace.
        for item in list where !seen.contains(item.id) && display(for: item.rect) == screen {
            if item.rect.contains(screen), item.id != front.id, entries[item.id] == nil,
               !groups.contains(where: { $0.windows[item.id] != nil }) { break }
            if let group = groups.first(where: { $0.windows[item.id] != nil }) {
                seen.formUnion(group.tree.ids)
                guard !group.hidden, group.tree.ids.allSatisfy(visible.contains) else { continue }
                let unit = FloatingUnit(home: group.home, minimum: group.tree.minimum(group.minimum, gap: group.gap),
                                        content: group.preferred, manual: group.manual)
                let goal = !enabled ? group.home : group === active
                    ? unit.focused(on: screen, margin: margin, strip: strip)
                    : unit.reachable(behind: covers, on: screen, strip: strip)
                covers.append(goal)
                guard !goal.near(group.box),
                      let frames = group.tree.frames(in: goal, gap: group.gap, sizes: group.minimum) else { continue }
                let actual = group.actual
                for (id, rect) in frames {
                    guard let window = group.windows[id], let current = actual[id] else { continue }
                    changes.append(FrameChange(window, current, rect))
                }
                moved.append((group, group.box, goal))
                continue
            }
            guard enabled || entries[item.id] != nil else { continue }
            if let known = entries[item.id], !known.last.near(item.rect, tolerance: 4) {
                remember(item.id, item.rect)
            }
            let focused = item.id == front.id
            let minimum = CGSize(width: min(200, item.rect.width), height: min(140, item.rect.height))
            var unit = entries[item.id]?.unit ?? FloatingUnit(home: item.rect, minimum: minimum,
                                                               manual: manual[item.id] != nil)
            let background = unit.reachable(behind: covers, on: screen, strip: strip)
            if !focused && background == item.rect && entries[item.id] == nil { covers.append(item.rect); continue }
            guard let window = entries[item.id]?.window ?? (item.allowed(prompt: false) ? item.resolve() : nil),
                  window.available else { covers.append(item.rect); continue }
            if enabled && focused && !unit.manual && item.rect.near(unit.home) {
                unit.content = window.preferredSize(in: unit.home)
            }
            let goal = !enabled ? unit.home : focused
                ? unit.focused(on: screen, margin: margin, strip: strip) : background
            covers.append(goal)
            entries[item.id] = Entry(window: window, unit: unit, last: item.rect)
            if !goal.near(item.rect) {
                changes.append(FrameChange(window, item.rect, goal))
                singles.append(item.id)
            }
        }
        entries = entries.filter { visible.contains($0.key) || $0.value.window.attribute(kAXRoleAttribute) != nil }
        manual = manual.filter { visible.contains($0.key) }
        guard !changes.isEmpty else { return }
        motion.run(on: front.rect, seconds: 0.39) { t in
            for change in changes { change.advance(t) }
        } end: { [weak self] in
            guard let self else { return }
            for change in changes { change.advance(1) }
            for id in singles {
                if let frame = self.entries[id]?.window.frame { self.entries[id]?.last = frame }
            }
            for (group, old, target) in moved {
                group.box = target
                if !group.settle() { group.box = old; _ = group.settle() }
            }
        }
    }
}
