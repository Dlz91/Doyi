import AppKit

// Both proofs use the same grid, crop and shadow.
let variant = CommandLine.arguments.dropFirst().first ?? ""
let source = URL(fileURLWithPath: "Tools/Apricot\(variant).png")
let output = URL(fileURLWithPath: ".build/Doyi\(variant).iconset")
let artwork = try NSImage(data: Data(contentsOf: source))!
artwork.size = NSSize(width: 1254, height: 1254)
let face = NSRect(x: 126, y: 136, width: 1002, height: 1002)
let frame = NSRect(x: 100, y: 100, width: 824, height: 824)

func iconMask() -> NSBezierPath {
    let mask = NSBezierPath()
    mask.move(to: NSPoint(x: 512, y: 100))
    var turn = AffineTransform()
    turn.translate(x: 512, y: 512)
    turn.rotate(byDegrees: -90)
    turn.translate(x: -512, y: -512)
    for _ in 0..<4 {
        mask.line(to: .init(x: 616, y: 100))
        mask.curve(
            to: .init(x: 838, y: 141), controlPoint1: .init(x: 724, y: 100), controlPoint2: .init(x: 782, y: 101))
        mask.curve(
            to: .init(x: 883, y: 186), controlPoint1: .init(x: 855, y: 153), controlPoint2: .init(x: 871, y: 169))
        mask.curve(
            to: .init(x: 924, y: 408), controlPoint1: .init(x: 923, y: 242), controlPoint2: .init(x: 924, y: 300))
        mask.line(to: .init(x: 924, y: 512))
        mask.transform(using: turn)
    }
    mask.close()
    return mask
}

let mask = iconMask()
func drawIcon(pixels: Int) {
    NSGraphicsContext.saveGraphicsState()
    let scale = CGFloat(pixels) / 1024
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.24)
    shadow.shadowOffset = NSSize(width: 0, height: -12 * scale)
    shadow.shadowBlurRadius = 22 * scale
    shadow.set()
    NSColor.white.setFill()
    mask.fill()
    NSGraphicsContext.restoreGraphicsState()

    mask.addClip()
    NSGraphicsContext.current?.imageInterpolation = .high
    artwork.draw(in: frame, from: face, operation: .sourceOver, fraction: 1)
}

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let factor = CGFloat(pixels) / 1024
        NSGraphicsContext.current?.cgContext.scaleBy(x: factor, y: factor)
        drawIcon(pixels: pixels)
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(points)x\(points)" + (scale == 2 ? "@2x" : "") + ".png"
        try bitmap.representation(using: .png, properties: [:])!.write(
            to: output.appendingPathComponent(name))
    }
}
