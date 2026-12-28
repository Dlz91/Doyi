import AppKit
import UniformTypeIdentifiers

extension Checks {
    @MainActor static func checkSchemeIcons() {
        let schemes = Group.links.examples.components(separatedBy: " ") + ["custom-scheme"]
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            NSAppearance(named: appearance)!.performAsCurrentDrawingAppearance {
                var icons = Set<Data>()
                for scheme in schemes {
                    let entry = Entry(id: .scheme(scheme), group: .links, title: scheme, tags: [])
                    let bitmap = NSBitmapImageRep(
                        bitmapDataPlanes: nil, pixelsWide: 32, pixelsHigh: 36,
                        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                    NSGraphicsContext.saveGraphicsState()
                    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
                    NSColor.textBackgroundColor.setFill()
                    let rect = NSRect(x: 0, y: 0, width: 32, height: 36)
                    rect.fill()
                    TypeIcon.image(entry).draw(in: rect)
                    NSGraphicsContext.restoreGraphicsState()
                    // Sample inside the badge so its outer edge cannot mask a missing symbol.
                    let background = bitmap.colorAt(x: 3, y: 18)!
                    var visiblePixels = 0
                    var colorfulPixels = 0
                    for x in 8..<24 {
                        for y in 10..<26 {
                            let pixel = bitmap.colorAt(x: x, y: y)!
                            let difference = max(
                                abs(pixel.redComponent - background.redComponent),
                                abs(pixel.greenComponent - background.greenComponent),
                                abs(pixel.blueComponent - background.blueComponent))
                            if difference > 0.2 { visiblePixels += 1 }
                            let rgb = [pixel.redComponent, pixel.greenComponent, pixel.blueComponent]
                            if rgb.max()! - rgb.min()! > 0.2 { colorfulPixels += 1 }
                        }
                    }
                    precondition(visiblePixels >= 12, "Invisible scheme symbol: \(scheme) in \(appearance)")
                    precondition(colorfulPixels >= 12, "Gray scheme symbol: \(scheme) in \(appearance)")
                    if ["https", "http", "mailto", "webcal", "ssh", "tel", "custom-scheme"].contains(scheme) {
                        precondition(
                            icons.insert(bitmap.representation(using: .png, properties: [:])!).inserted,
                            "Duplicate scheme icon: \(scheme)")
                    }
                }
            }
        }
        print("PASS link symbols on light and dark backgrounds")
    }

}
