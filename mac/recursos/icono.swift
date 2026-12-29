// Dibuja recursos/Estudio.icns: swift recursos/icono.swift <carpeta .iconset>
import AppKit
let d = CommandLine.arguments[1]
try! FileManager.default.createDirectory(atPath: d, withIntermediateDirectories: true)
for (n, l) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128), ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: l, pixelsHigh: l, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
    let e = CGFloat(l) / 1024
    NSGraphicsContext.current!.cgContext.scaleBy(x: e, y: e)
    NSColor(red: 0.12, green: 0.36, blue: 0.29, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185).fill()
    let crema = NSColor(red: 0.96, green: 0.96, blue: 0.93, alpha: 1)
    crema.setStroke(); crema.setFill()
    let arco = NSBezierPath(); arco.lineWidth = 58
    arco.move(to: NSPoint(x: 387, y: 540)); arco.line(to: NSPoint(x: 387, y: 625))
    arco.appendArc(withCenter: NSPoint(x: 512, y: 625), radius: 125, startAngle: 180, endAngle: 0, clockwise: true)
    arco.line(to: NSPoint(x: 637, y: 540)); arco.stroke()
    NSBezierPath(roundedRect: NSRect(x: 312, y: 260, width: 400, height: 310), xRadius: 54, yRadius: 54).fill()
    NSColor(red: 0.12, green: 0.36, blue: 0.29, alpha: 1).setStroke()
    let t = NSBezierPath(); t.lineWidth = 50; t.lineCapStyle = .round; t.lineJoinStyle = .round
    t.move(to: NSPoint(x: 432, y: 412)); t.line(to: NSPoint(x: 490, y: 354)); t.line(to: NSPoint(x: 596, y: 472)); t.stroke()
    try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(d)/icon_\(n).png"))
}
