import AppKit

enum MoonIcon {
    static func image(blocked: Bool, size: CGFloat = 20) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
            guard let context = NSGraphicsContext.current else { return false }
            NSGraphicsContext.saveGraphicsState()
            let transform = AffineTransform(scale: size / 20)
            (transform as NSAffineTransform).concat()
            NSColor.black.setFill()
            NSBezierPath(ovalIn: NSRect(x: 2.5, y: 2.5, width: 15, height: 15)).fill()
            context.compositingOperation = .clear
            NSBezierPath(ovalIn: NSRect(x: -1.4, y: 6.4, width: 14.3, height: 14.3)).fill()
            if blocked {
                let slash = NSBezierPath()
                slash.move(to: NSPoint(x: 3, y: 17))
                slash.line(to: NSPoint(x: 17, y: 3))
                slash.lineCapStyle = .round
                slash.lineWidth = 4.6
                slash.stroke()
                context.compositingOperation = .sourceOver
                NSColor.black.setStroke()
                slash.lineWidth = 1.8
                slash.stroke()
            }
            NSGraphicsContext.restoreGraphicsState()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = blocked ? "Перечёркнутый полумесяц: запрет сна включён" : "Полумесяц: сон разрешён"
        return image
    }

    static func export(to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for blocked in [false, true] {
            let icon = image(blocked: blocked, size: 128)
            guard let tiff = icon.tiffRepresentation,
                  let bitmap = NSBitmapImageRep(data: tiff),
                  let png = bitmap.representation(using: .png, properties: [:]) else {
                throw SleepError.message("Не удалось сохранить значок.")
            }
            try png.write(to: directory.appendingPathComponent(blocked ? "moon-blocked.png" : "moon-allowed.png"))
        }
    }
}
