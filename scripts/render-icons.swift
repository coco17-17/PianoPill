import AppKit

// The iconset is rendered from a 1024-point canvas, including the macOS optical margin.
func color(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func shape(_ rect: CGRect, _ radius: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
}

func shade(_ path: NSBezierPath, _ colors: [NSColor], angle: CGFloat = 90) {
    NSGradient(colors: colors)!.draw(in: path, angle: angle)
}

func rim(_ path: NSBezierPath, _ ink: NSColor, _ width: CGFloat) {
    ink.setStroke()
    path.lineWidth = width
    path.stroke()
}

func shadow(_ path: NSBezierPath, _ ink: NSColor, _ blur: CGFloat, _ offset: CGFloat) {
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = ink
    shadow.shadowOffset = CGSize(width: 0, height: -offset)
    shadow.shadowBlurRadius = blur
    shadow.set()
    ink.setFill()
    path.fill()
    NSGraphicsContext.restoreGraphicsState()
}

func drawIcon(pixels: Int, installer: Bool) {
    let small = pixels <= 32
    let scale = CGFloat(pixels) / 1024
    let bounds = CGRect(x: 100, y: 100, width: 824, height: 824)
    let base = shape(bounds, 192)
    shadow(base, color(0x011d49, 0.58), 26 * scale, 12 * scale)
    shade(base, [color(0x072881), color(0x075dc7), color(0x2696ff), color(0x6fddff)], angle: 62)
    rim(base, color(0x06295b, 0.30), 3)
    rim(shape(bounds.insetBy(dx: 6, dy: 6), 186), color(0xffffff, 0.35), 6)

    if installer {
        let bezel = shape(CGRect(x: 100, y: 100, width: 824, height: 204), 100)
        shade(bezel, [color(0x62768f), color(0xb4c1d2), color(0xf6faff)])
        rim(bezel, color(0x24354d, 0.55), 4)
        let slot = shape(CGRect(x: 199, y: 188, width: 435, height: 33), 17)
        shade(slot, [color(0x384863), color(0x101d35)])
        rim(slot, color(0xffffff, 0.72), 3)
        let indicator = NSBezierPath(ovalIn: CGRect(x: 774, y: 179, width: 48, height: 48))
        shade(indicator, [color(0x00ab83), color(0x8fffe3)])
        rim(indicator, color(0x385666), 5)
    }

    let center: CGFloat = small ? (installer ? 608 : 544) : (installer ? 594 : 520)
    let pitch: CGFloat = small ? 128 : 136
    let size: CGFloat = pixels == 16 ? 64 : (small ? 96 : 108)
    let start: CGFloat = small ? 192 : 196
    for row in -1...1 {
        for column in 0...3 {
            if row == -1 && column == 2 { continue }
            let space = row == -1 && column == 1
            let frame = CGRect(x: start + CGFloat(column) * pitch,
                               y: center + CGFloat(row) * pitch - (small ? 32 : 54),
                               width: space ? size + pitch : size, height: size)
            let face = shape(frame, small ? 12 : 28)
            if !small {
                let lip = shape(frame.offsetBy(dx: 0, dy: -11), 28)
                shadow(lip, color(0x001856, 0.80), 18 * scale, 10 * scale)
                shade(lip, [color(0x8dbcf9), color(0xe3f9ff)])
            }
            shade(face, [color(0xe2efff), .white], angle: 65)
            if !small { rim(face, color(0xffffff, 0.86), 3) }
        }
    }

    let rail = shape(CGRect(x: small ? 768 : 780, y: center - (small ? 160 : 198),
                            width: small ? 64 : 56, height: small ? 320 : 388), 28)
    shadow(rail, color(0x04307d, 0.75), 14 * scale, 7 * scale)
    shade(rail, [color(0x63fff4), color(0xc2fff8), color(0xf6ffff)], angle: 12)
    rim(rail, color(0xffffff, 0.88), small ? 10 : 4)
}

let files = FileManager.default
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let temporary = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try files.createDirectory(at: temporary, withIntermediateDirectories: true)
defer { try? files.removeItem(at: temporary) }

for name in ["PianoPill", "Installer"] {
    let set = temporary.appendingPathComponent("\(name).iconset")
    try files.createDirectory(at: set, withIntermediateDirectories: false)
    for points in [16, 32, 128, 256, 512] {
        for factor in [1, 2] {
            let pixels = points * factor
            let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                          bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                          colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            bitmap.size = CGSize(width: 1024, height: 1024)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            drawIcon(pixels: pixels, installer: name == "Installer")
            NSGraphicsContext.restoreGraphicsState()
            let suffix = factor == 2 ? "@2x" : ""
            let data = bitmap.representation(using: .png, properties: [:])!
            try data.write(to: set.appendingPathComponent("icon_\(points)x\(points)\(suffix).png"))
            if points == 256 && factor == 1 {
                try data.write(to: root.appendingPathComponent("docs/images/\(name.lowercased()).png"))
            }
        }
    }
    let output = root.appendingPathComponent("PianoPill/Resources/\(name).icns")
    let convert = try Process.run(URL(fileURLWithPath: "/usr/bin/iconutil"),
                                  arguments: ["-c", "icns", "-o", output.path, set.path])
    convert.waitUntilExit()
    guard convert.terminationStatus == 0 else { exit(convert.terminationStatus) }
}
