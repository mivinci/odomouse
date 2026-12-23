import AppKit

@main
struct Icon {
    static func main() throws {
        let iconset = URL(fileURLWithPath: CommandLine.arguments[1])
        for size in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let pixels = size * scale
                let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                              bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                              colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
                let context = NSGraphicsContext.current!.cgContext
                context.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
                let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824),
                                        xRadius: 188, yRadius: 188)
                NSGradient(starting: NSColor(srgbRed: 0.03, green: 0.29, blue: 0.84, alpha: 1),
                           ending: NSColor(srgbRed: 0.18, green: 0.74, blue: 1, alpha: 1))!.draw(in: tile, angle: 70)
                let scaleFactor: CGFloat = pixels <= 32 ? 35 : 33
                context.translateBy(x: 512 - 10 * scaleFactor, y: 512 - 10 * scaleFactor)
                context.scaleBy(x: scaleFactor, y: scaleFactor)
                Logo.draw(in: context, template: false)
                NSGraphicsContext.restoreGraphicsState()
                let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
                try bitmap.representation(using: .png, properties: [:])!.write(to: iconset.appendingPathComponent(name))
            }
        }
    }
}
