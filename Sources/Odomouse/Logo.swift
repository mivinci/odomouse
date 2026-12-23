import AppKit

enum Logo {
    // A 20-point, bottom-up grid keeps the menu symbol aligned at 1x and 2x.
    static func draw(in context: CGContext, template: Bool) {
        let ink = template ? NSColor.black : .white
        let center = CGPoint(x: 10, y: 9)
        context.setLineCap(.round)
        context.setLineWidth(template ? 1.9 : 2.25)
        context.setStrokeColor(ink.cgColor)
        let opening: CGFloat = .pi * 0.22
        context.addArc(center: center, radius: 8, startAngle: -opening, endAngle: .pi + opening, clockwise: false)
        context.strokePath()
        if !template {
            context.setStrokeColor(NSColor(srgbRed: 0.39, green: 1, blue: 0.73, alpha: 1).cgColor)
            context.addArc(center: center, radius: 8, startAngle: .pi * 0.86, endAngle: .pi + opening, clockwise: false)
            context.strokePath()
        }

        let body = CGRect(x: 6.5, y: 2, width: 7, height: 11)
        let wheelWidth: CGFloat = template ? 2 : 1.45
        let wheel = CGRect(x: 10 - wheelWidth / 2, y: 8.25, width: wheelWidth, height: 3.1)
        context.addPath(CGPath(roundedRect: body, cornerWidth: 3.5, cornerHeight: 3.5, transform: nil))
        context.addPath(CGPath(roundedRect: wheel, cornerWidth: wheelWidth / 2, cornerHeight: wheelWidth / 2, transform: nil))
        context.setFillColor(ink.cgColor)
        context.fillPath(using: .evenOdd)
    }

    static let menuImage: NSImage = {
        let image = NSImage(size: NSSize(width: 20, height: 20), flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            draw(in: context, template: true)
            return true
        }
        image.isTemplate = true
        return image
    }()
}
