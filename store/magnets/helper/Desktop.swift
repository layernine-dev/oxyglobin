import AppKit

extension AXUIElement {
    func attribute(_ name: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, name as CFString, &result) == .success else { return nil }
        return result
    }

    var frame: CGRect? {
        guard let p = attribute(kAXPositionAttribute), let s = attribute(kAXSizeAttribute),
              CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(p as! AXValue, .cgPoint, &point),
              AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: point, size: size)
    }

    var available: Bool {
        var writable = DarwinBoolean(false)
        return attribute(kAXSubroleAttribute) as? String == kAXStandardWindowSubrole &&
            attribute("AXFullScreen") as? Bool != true && attribute(kAXMinimizedAttribute) as? Bool != true &&
            AXUIElementIsAttributeSettable(self, kAXPositionAttribute as CFString, &writable) == .success && writable.boolValue
    }

    func place(_ rect: CGRect, from before: CGRect) {
        var p = rect.origin, s = rect.size
        if before.size != s, let value = AXValueCreate(.cgSize, &s) {
            AXUIElementSetAttributeValue(self, kAXSizeAttribute as CFString, value)
        }
        if before.origin != p, let value = AXValueCreate(.cgPoint, &p) {
            AXUIElementSetAttributeValue(self, kAXPositionAttribute as CFString, value)
        }
    }

    func raise() { AXUIElementPerformAction(self, kAXRaiseAction as CFString) }
}

// Window server bounds are available without recording screen contents.
// Resolve an AX handle only for the dragged window and nearby candidates.
struct Surface {
    let id: Int
    let pid: pid_t
    let rect: CGRect

    static func visible() -> [Surface] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        return (list as? [[String: Any]] ?? []).compactMap { item in
            guard item[kCGWindowLayer as String] as? Int == 0,
                  let id = item[kCGWindowNumber as String] as? Int,
                  let pid = item[kCGWindowOwnerPID as String] as? pid_t, pid != getpid(),
                  let bounds = item[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds), rect.width >= 120, rect.height >= 80
            else { return nil }
            return Surface(id: id, pid: pid, rect: rect)
        }
    }

    func allowed(prompt: Bool) -> Bool {
        guard let app = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier else { return false }
        let options: [String: Any] = [
            kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt,
            kAXTrustedCheckOptionTargetBundleIdentifier as String: app
        ]
        let granted = AXIsProcessTrustedWithOptions(options as CFDictionary)
        if prompt && !granted {
            let name = NSRunningApplication(processIdentifier: pid)?.localizedName ?? "this app"
            notify("Allow Oxyglobin to control \(name), then drag again")
        }
        return granted
    }

    func resolve() -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.12)
        let windows = app.attribute(kAXWindowsAttribute) as? [AXUIElement] ?? []
        return windows.first { window in
            AXUIElementSetMessagingTimeout(window, 0.12)
            return window.frame?.near(rect, tolerance: 4) == true && window.available
        }
    }
}

func display(for rect: CGRect) -> CGRect? {
    guard let height = NSScreen.screens.first?.frame.height else { return nil }
    let frames = NSScreen.screens.map { screen in
        let r = screen.visibleFrame
        return CGRect(x: r.minX, y: height - r.maxY, width: r.width, height: r.height)
    }
    func area(_ r: CGRect) -> CGFloat {
        let part = rect.intersection(r)
        return part.isNull ? 0 : part.width * part.height
    }
    return frames.filter { area($0) > 0 }.max { area($0) < area($1) }
}

final class Group {
    var tree: WindowLayout
    var box: CGRect
    var home: CGRect
    var preferred: CGSize?
    var manual = false
    var windows: [Int: AXUIElement]
    var minimum: [Int: CGSize] = [:]
    var hidden = false
    let gap: CGFloat = 7

    init(_ layout: WindowLayout, _ bounds: CGRect, _ members: [Int: AXUIElement]) {
        tree = layout
        box = bounds
        home = bounds
        windows = members
    }

    func measureContent() {
        var sizes = [Int: CGSize]()
        for (id, window) in windows {
            guard let frame = window.frame else { continue }
            sizes[id] = window.preferredSize(in: frame) ?? frame.size
        }
        preferred = tree.minimum(sizes, gap: gap)
    }

    var actual: [Int: CGRect] { windows.compactMapValues { $0.frame } }

    func apply(_ frames: [Int: CGRect], except skip: Int? = nil) {
        for (id, rect) in frames where id != skip {
            guard let w = windows[id], let current = w.frame, !current.near(rect, tolerance: 0.5) else { continue }
            w.place(rect, from: current)
        }
    }

    // Some applications expose no minimum. Learn it from the first refused resize.
    func settle() -> Bool {
        for _ in 0..<3 {
            guard let wanted = tree.frames(in: box, gap: gap, sizes: minimum) else { return false }
            apply(wanted)
            let got = actual
            if wanted.allSatisfy({ got[$0.key]?.near($0.value) == true }) { return true }
            for (id, r) in got {
                guard let goal = wanted[id] else { continue }
                var size = minimum[id] ?? CGSize(width: 160, height: 100)
                if r.width > goal.width + 2 { size.width = max(size.width, r.width) }
                if r.height > goal.height + 2 { size.height = max(size.height, r.height) }
                minimum[id] = size
            }
        }
        return false
    }

    func minimize(_ flag: Bool) {
        for w in windows.values {
            AXUIElementSetAttributeValue(w, kAXMinimizedAttribute as CFString, flag ? kCFBooleanTrue : kCFBooleanFalse)
        }
        hidden = flag
    }
}

extension AXUIElement {
    // Read geometry only. Document contents, selected text and titles stay in the app.
    // A scroll area may publish a document larger than its viewport. Fixed controls
    // instead give a useful lower bound for a compact window.
    func preferredSize(in frame: CGRect) -> CGSize? {
        var budget = 36
        var extent = CGRect.null
        var overflow = CGSize.zero
        var controls = 0
        func visit(_ node: AXUIElement, _ level: Int) {
            guard level < 4, budget > 0 else { return }
            let children = node.attribute(kAXChildrenAttribute) as? [AXUIElement] ?? []
            for child in children.prefix(16) {
                guard budget > 0 else { return }
                budget -= 1
                let role = child.attribute(kAXRoleAttribute) as? String ?? ""
                if role == "AXGroup" || role == "AXSplitGroup" { visit(child, level + 1); continue }
                if role == "AXScrollArea" {
                    guard let viewport = child.frame else { continue }
                    let docs = child.attribute(kAXContentsAttribute) as? [AXUIElement] ?? []
                    for doc in docs.prefix(2) {
                        guard let bounds = doc.frame else { continue }
                        overflow.width = max(overflow.width, bounds.width - viewport.width)
                        overflow.height = max(overflow.height, bounds.height - viewport.height)
                    }
                    if child.attribute(kAXVerticalScrollBarAttribute) != nil { overflow.height = max(overflow.height, 96) }
                    if child.attribute(kAXHorizontalScrollBarAttribute) != nil { overflow.width = max(overflow.width, 120) }
                } else if ["AXTextArea", "AXWebArea", "AXImage", "AXStaticText", "AXTextField", "AXTable", "AXList", "AXOutline"].contains(role),
                          let bounds = child.frame, bounds.width > 0, bounds.height > 0 {
                    extent = extent.union(bounds)
                    controls += 1
                }
            }
        }
        visit(self, 0)
        if overflow != .zero {
            return CGSize(width: frame.width + min(overflow.width, frame.width * 0.4),
                          height: frame.height + min(overflow.height, frame.height * 0.45))
        }
        guard !extent.isNull, controls >= 2 || extent.width > frame.width * 0.4 else { return nil }
        return CGSize(width: max(frame.width * 0.8, extent.maxX - frame.minX + 20),
                      height: max(frame.height * 0.8, extent.maxY - frame.minY + 20))
    }
}
