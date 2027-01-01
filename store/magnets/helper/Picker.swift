import AppKit

private extension WindowLayout.Arrangement {
    var title: String {
        switch self {
        case .columns: return "Columns"
        case .rows: return "Rows"
        case .mainStack: return "Main + Stack"
        case .bento: return "Bento"
        }
    }
}

private final class Tile: NSButton {
    var preview: [CGRect] = []
    var accent = NSColor.controlAccentColor
    private var hovered = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) { hovered = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hovered = false; needsDisplay = true }

    override func draw(_ dirtyRect: NSRect) {
        let selected = state == .on
        let ink = selected ? NSColor.white : NSColor.labelColor
        if selected || hovered || isHighlighted {
            (selected ? accent : accent.withAlphaComponent(0.16)).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 2, dy: 2), xRadius: 11, yRadius: 11).fill()
        }
        for (index, rect) in preview.enumerated() {
            ink.withAlphaComponent(index == 0 ? 1 : 0.62).setFill()
            NSBezierPath(roundedRect: rect, xRadius: 2, yRadius: 2).fill()
        }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: ink
        ]
        let label = title as NSString
        label.draw(at: CGPoint(x: ((bounds.width - label.size(withAttributes: attributes).width) / 2).rounded(), y: 40),
                   withAttributes: attributes)
    }
}

// A nonactivating panel keeps focus in the document, even across repeated choices.
final class Picker: NSObject {
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
    private var pending: DispatchWorkItem?
    private weak var group: Group?
    private var buttons: [Tile] = []
    var choose: ((Group, WindowLayout.Arrangement) -> Void)?

    override init() {
        super.init()
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.transient, .moveToActiveSpace, .ignoresCycle]
        let material = NSVisualEffectView()
        material.material = .popover
        material.state = .active
        material.wantsLayer = true
        material.layer?.cornerRadius = 16
        material.layer?.masksToBounds = true
        panel.contentView = material
    }

    func focusChanged(to id: Int?) {
        guard let group else { return }
        if let id, group.windows[id] != nil { return }
        hide()
    }

    func hide() {
        pending?.cancel()
        pending = nil
        group = nil
        if panel.isVisible { panel.orderOut(nil) }
    }

    private func trigger(_ g: Group) -> CGRect {
        CGRect(x: g.box.midX - 70, y: g.box.minY, width: 140, height: 28)
    }

    func track(_ point: CGPoint, groups: [Group], tint: NSColor, moving: Bool) {
        if let group {
            if panel.isVisible {
                let frame = panel.frame.insetBy(dx: -5, dy: -5)
                if frame.contains(NSEvent.mouseLocation) ||
                    CGRect(x: group.box.midX - frame.width / 2, y: group.box.minY - 5,
                           width: frame.width, height: 36).contains(point) { return }
            } else if trigger(group).contains(point) { return }
            hide()
        }
        guard !moving, let g = groups.first(where: { !$0.hidden && trigger($0).contains(point) }) else { return }
        group = g
        let work = DispatchWorkItem { [weak self, weak g] in
            guard let self, let g, self.group === g else { return }
            self.pending = nil
            let list = Surface.visible()
            guard let front = list.first, g.windows[front.id] != nil,
                  g.tree.ids.allSatisfy(Set(list.map(\.id)).contains),
                  let screen = display(for: g.box), let height = NSScreen.screens.first?.frame.height
            else { self.hide(); return }
            self.show(g, tint: tint, screen: screen, height: height)
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.24, execute: work)
    }

    private func show(_ g: Group, tint: NSColor, screen: CGRect, height: CGFloat) {
        let styles = g.tree.arrangements
        let width = CGFloat(styles.count) * 102 + 8
        let x = max(screen.minX, min(screen.maxX - width, g.box.midX - width / 2))
        let top = max(screen.minY, g.box.minY - 68)
        panel.setFrame(CGRect(x: x, y: height - top - 68, width: width, height: 68), display: false)
        buttons.forEach { $0.removeFromSuperview() }
        buttons = styles.enumerated().map { index, style in
            let tile = Tile(frame: CGRect(x: 4 + CGFloat(index) * 102, y: 4, width: 102, height: 60))
            tile.isBordered = false
            tile.title = style.title
            tile.tag = index
            tile.target = self
            tile.action = #selector(selectTile(_:))
            tile.accent = tint
            tile.addTrackingArea(NSTrackingArea(rect: tile.bounds, options: [.mouseEnteredAndExited, .activeAlways],
                                                owner: tile, userInfo: nil))
            let layout = g.tree.arranged(style)
            let sample = CGRect(x: 0, y: 0, width: 470, height: 270)
            let sizes = Dictionary(uniqueKeysWithValues: layout.ids.map { ($0, CGSize.zero) })
            if let frames = layout.frames(in: sample, gap: 20, sizes: sizes) {
                tile.preview = layout.ids.compactMap { frames[$0]?.applying(CGAffineTransform(a: 0.1, b: 0, c: 0, d: 0.1, tx: 28, ty: 8)) }
            }
            panel.contentView?.addSubview(tile)
            return tile
        }
        refresh(g)
        panel.orderFrontRegardless()
    }

    func refresh(_ g: Group) {
        guard group === g else { return }
        for tile in buttons {
            let layout = g.tree.arranged(g.tree.arrangements[tile.tag])
            tile.state = g.tree.sameSplits(as: layout) ? .on : .off
            tile.isEnabled = layout.frames(in: g.box, gap: g.gap, sizes: g.minimum) != nil
            tile.alphaValue = tile.isEnabled ? 1 : 0.35
        }
    }

    @objc private func selectTile(_ tile: Tile) {
        guard let group else { return }
        choose?(group, group.tree.arrangements[tile.tag])
    }
}
