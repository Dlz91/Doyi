import AppKit

// One monochrome silhouette for both the normal and menu-only processes.
enum MenuIcon {
    static func make() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            let bird = NSBezierPath()
            bird.windingRule = .evenOdd
            func curve(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ x: CGFloat, _ y: CGFloat) {
                bird.curve(
                    to: .init(x: x, y: y), controlPoint1: .init(x: x1, y: y1), controlPoint2: .init(x: x2, y: y2))
            }

            // Raised tail, rounded head and short beak.
            bird.move(to: .init(x: 3.1, y: 8.9))
            curve(-1.5, 2.5, 2.7, 0.2, 4.5, 4.0)
            bird.line(to: .init(x: 5.2, y: 5.6))
            curve(7.5, 2.0, 10.7, -0.3, 13.2, 3.3)
            curve(15.6, 3.4, 15.6, 4.0, 13.7, 5.3)
            curve(14.5, 10.0, 11.9, 13.6, 8.1, 13.6)
            curve(6.2, 13.6, 5.0, 13.0, 4.0, 12.0)
            curve(1.8, 12.3, 1.4, 11.1, 3.1, 8.9)
            bird.close()

            // Cut the eye and the folded edge of the paper wing out of the ink.
            bird.appendOval(in: NSRect(x: 10.3, y: 3.2, width: 1.6, height: 1.6))
            bird.move(to: .init(x: 3.1, y: 10.7))
            curve(5.2, 7.6, 6.0, 11.9, 11.5, 5.7)
            curve(10.9, 8.3, 8.0, 10.7, 6.6, 10.7)
            curve(5.1, 10.7, 5.3, 9.5, 3.1, 10.7)
            bird.close()

            // The perch ends in a small open leaf.
            bird.move(to: .init(x: 1.6, y: 13.8))
            curve(5.2, 15.4, 11.4, 15.0, 13.4, 13.6)
            curve(11.5, 10.5, 16.3, 9.5, 17.0, 7.9)
            curve(18.9, 16.6, 8.0, 18.0, 1.0, 15.2)
            curve(0.1, 14.8, 0.7, 13.5, 1.6, 13.8)
            bird.close()
            bird.move(to: .init(x: 15.9, y: 10.6))
            curve(13.6, 11.7, 14.2, 13.5, 15.3, 12.5)
            curve(15.7, 12.1, 15.9, 11.3, 15.9, 10.6)
            bird.close()

            NSColor.black.setFill()
            bird.fill()
            for x: CGFloat in [6.3, 9.0] {
                NSBezierPath(
                    roundedRect: NSRect(x: x, y: 12.7, width: 1.35, height: 2.7),
                    xRadius: 0.65, yRadius: 0.65
                ).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
