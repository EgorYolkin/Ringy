import AppKit

let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
for size in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let pixels = size * scale
    guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels,
      pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
      let context = NSGraphicsContext(bitmapImageRep: bitmap) else { fatalError("No context") }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    let unit = CGFloat(pixels) / 512
    context.cgContext.scaleBy(x: unit, y: unit)
    let tile = NSBezierPath(roundedRect: NSRect(x: 34, y: 34, width: 444, height: 444),
      xRadius: 102, yRadius: 102)
    let blue = NSColor(srgbRed: 0.21, green: 0.23, blue: 0.40, alpha: 1)
    let night = NSColor(srgbRed: 0.04, green: 0.05, blue: 0.12, alpha: 1)
    NSGradient(starting: blue, ending: night)?.draw(in: tile, angle: -70)
    let accent = NSColor(srgbRed: 0.81, green: 0.74, blue: 0.98, alpha: 1)
    for index in 0..<6 {
      let arc = NSBezierPath()
      let start = CGFloat(index * 60) + 10
      arc.appendArc(withCenter: NSPoint(x: 256, y: 256), radius: index == 0 ? 154 : 136,
        startAngle: start, endAngle: start + 40)
      arc.lineWidth = 52
      arc.lineCapStyle = .round
      (index == 0 ? accent : NSColor.white.withAlphaComponent(0.94 - CGFloat(index) * 0.09)).setStroke()
      arc.stroke()
    }
    accent.setFill()
    NSBezierPath(ovalIn: NSRect(x: 219, y: 219, width: 74, height: 74)).fill()
    NSGraphicsContext.restoreGraphicsState()
    let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
    guard let data = bitmap.representation(using: .png, properties: [:]) else { fatalError(name) }
    try data.write(to: directory.appendingPathComponent(name))
  }
}
