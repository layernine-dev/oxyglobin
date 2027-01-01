import CoreGraphics
import Foundation

@main
struct LayoutTests {
    static func main() {
        let goal = CGPoint(x: 150, y: -90)
        var slow = WindowFollower(), fast = WindowFollower()
        for _ in 0..<6 { _ = slow.advance(toward: goal, seconds: 1.0 / 60) }
        for _ in 0..<12 { _ = fast.advance(toward: goal, seconds: 1.0 / 120) }
        precondition(abs(slow.offset.x - fast.offset.x) < 0.001)
        precondition(slow.offset.x > 0 && slow.offset.x < goal.x)
        for _ in 0..<60 { _ = slow.advance(toward: goal, seconds: 1.0 / 60) }
        precondition(slow.offset == goal)
        for _ in 0..<60 { _ = slow.advance(toward: .zero, seconds: 1.0 / 60) }
        precondition(slow.offset == .zero)
        precondition(WindowFollower.neck(at: 120) < WindowFollower.neck(at: 20))
        let desktop = CGRect(x: -1440, y: 30, width: 1440, height: 900)
        let editor = CGRect(x: -1400, y: 70, width: 600, height: 607)
        let notes = CGRect(x: -770, y: 140, width: 400, height: 300)
        precondition(JoinEdge.right.distance(notes, from: editor) == 30)
        for edge in JoinEdge.allCases {
            let origin = CGRect(x: 0, y: 0, width: 100, height: 100)
            for distance: CGFloat in [-220, -20, 0, 4, 7, 45] {
                let delta = (edge.first ? -1 : 1) * (100 + distance)
                let moved = origin.offsetBy(dx: edge.across ? delta : 10, dy: edge.across ? 10 : delta)
                precondition(edge.tension(moved, from: origin, gap: 7) == max(0, distance - 7))
            }
        }
        var box = JoinEdge.right.extending(editor, with: notes, gap: 7, on: desktop)
        let pair = WindowLayout.split(across: true, fraction: 0.6, .window(1), .window(2))
        let tree = pair.replacing(2, with: .split(across: false, fraction: 0.5, .window(2), .window(3)))!
        let frames = tree.frames(in: box, gap: 7, sizes: [:])!
        precondition(frames[1] == editor && frames[2]?.height == 300 && frames[3]?.minY == 377)
        precondition(pair.arrangements == [.columns, .rows])
        let rows = pair.arranged(.rows).frames(in: box, gap: 7, sizes: [:])!
        precondition(rows[1]?.width == box.width && rows[2]?.minY == 377)
        precondition(tree.sameSplits(as: tree.arranged(.mainStack)))
        let columns = tree.arranged(.columns)
        let tiles = columns.frames(in: box, gap: 7, sizes: [:])!
        precondition(tiles.values.allSatisfy { $0.height == box.height })
        precondition(tiles[1]!.maxX + 7 == tiles[2]!.minX && tiles[3]!.maxX == box.maxX)
        precondition(columns.frames(in: box, gap: 7, sizes: [1: editor.size, 2: notes.size]) == nil)
        let bento = columns.arranged(.bento)
        let panels = bento.frames(in: box, gap: 7, sizes: [:])!
        precondition(panels[1]!.maxY + 7 == panels[2]!.minY && panels[3]!.height == box.height)
        precondition(bento.arranged(.mainStack).sameSplits(as: tree))
        let four = tree.replacing(1, with: pair.replacing(2, with: .window(4)))!
        for style in four.arrangements { precondition(four.arranged(style).ids == four.ids) }
        var wide = editor
        wide.size.width += 150
        let changed = tree.resized(1, from: editor, to: wide, in: &box, gap: 7)
        let right = changed.frames(in: box, gap: 7, sizes: [3: CGSize(width: 320, height: 100)])!
        precondition(right[1]?.width == 680 && right[2]?.width == 320 && right[3]?.width == 320)
        precondition(tree.replacing(3, with: nil)?.frames(in: box, gap: 7, sizes: [:])?[2]?.height == 607)
        precondition(tree.frames(in: notes, gap: 7, sizes: [1: editor.size]) == nil)
        let behind = CGRect(x: -1200, y: 140, width: 400, height: 240)
        let unit = FloatingUnit(home: behind, minimum: CGSize(width: 250, height: 180),
                                content: CGSize(width: 700, height: 400))
        precondition(unit.reachable(behind: [editor], on: desktop, strip: 72).maxX == editor.maxX + 72)
        precondition(unit.reachable(behind: [notes], on: desktop, strip: 72) == behind)
        let left = CGRect(x: -1300, y: 120, width: 300, height: 240)
        let cover = left.offsetBy(dx: 300, dy: 0)
        precondition(unit.reachable(behind: [left, cover], on: desktop, strip: 72).minY == 94)
        precondition(unit.focused(on: desktop, margin: 12, strip: 72).width == 700)
        var fixed = unit
        fixed.manual = true
        precondition(fixed.focused(on: desktop, margin: 12, strip: 72) == behind)
        let taller = JoinEdge.bottom.accommodating(notes, at: editor, in: box, screen: desktop, gap: 7, margin: 12)
        precondition(taller.minY == box.minY && taller.height > box.height && taller.maxY < desktop.maxY)
        var huge = unit
        huge.content = CGSize(width: 5000, height: 9000)
        let constrained = huge.focused(on: desktop, margin: 16, strip: 120)
        precondition(constrained.width == desktop.width - 152 && constrained.height == desktop.height - 60)
        precondition(desktop.insetBy(dx: 16, dy: 16).contains(constrained))
        precondition(JoinEdge.left.accommodating(notes, at: frames[2]!, in: box, screen: desktop,
                                                 gap: 7, margin: 16) == box)
        precondition(editor.interpolated(to: notes, progress: 1) == notes)
    }
}
