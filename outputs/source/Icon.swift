import AppKit

// Draw at each output size so the socket and stem stay pixel-aligned in the Dock.
func render(_ pixels: Int, _ file: String) throws {
  let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  let context = NSGraphicsContext(bitmapImageRep: bitmap)!
  NSGraphicsContext.current = context
  let g = context.cgContext
  let scale = CGFloat(pixels) / 16
  g.translateBy(x: 0, y: CGFloat(pixels))
  g.scaleBy(x: scale, y: -scale)
  func color(_ rgb: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: 1)
  }
  let small = pixels <= 32
  let tile = NSBezierPath(roundedRect: NSRect(x: 1, y: 1, width: 14, height: 14),
                          xRadius: 3.45, yRadius: 3.45)
  if small {
    color(0x6242DE).setFill()
    tile.fill()
  } else {
    g.saveGState()
    g.setShadow(offset: CGSize(width: 0, height: -0.25 * scale), blur: 0.32 * scale,
                color: color(0x211058).withAlphaComponent(0.38).cgColor)
    color(0x382097).setFill()
    tile.fill()
    g.restoreGState()
    g.saveGState()
    tile.addClip()
    NSGradient(colors: [color(0x997BFF), color(0x6242DE), color(0x4521B4)])!
      .draw(from: NSPoint(x: 5, y: 1), to: NSPoint(x: 10, y: 15), options: [.drawsBeforeStartingLocation, .drawsAfterEndingLocation])
    tile.lineWidth = 0.19
    NSColor.white.withAlphaComponent(0.32).setStroke()
    tile.stroke()
    g.restoreGState()
  }
  let mark = NSBezierPath()
  mark.windingRule = .evenOdd
  mark.move(to: .init(x: 4, y: 13))
  mark.line(to: .init(x: 4, y: 3))
  mark.line(to: .init(x: 9, y: 3))
  mark.curve(to: .init(x: 12.5, y: 6.5), controlPoint1: .init(x: 11.15, y: 3), controlPoint2: .init(x: 12.5, y: 4.4))
  mark.curve(to: .init(x: 9, y: 10), controlPoint1: .init(x: 12.5, y: 8.6), controlPoint2: .init(x: 11.15, y: 10))
  mark.line(to: .init(x: 7, y: 10))
  mark.line(to: .init(x: 7, y: 13))
  mark.close()
  let top: CGFloat = pixels == 16 ? 5 : 5.5
  let cut: CGFloat = pixels == 16 ? 0 : 0.5
  mark.move(to: .init(x: 6, y: top + cut))
  mark.line(to: .init(x: 6 + cut, y: top))
  mark.line(to: .init(x: 10 - cut, y: top))
  mark.line(to: .init(x: 10, y: top + cut))
  mark.line(to: .init(x: 10, y: top + 2))
  mark.line(to: .init(x: 6, y: top + 2))
  mark.close()
  if !small {
    g.saveGState()
    g.setShadow(offset: CGSize(width: 0, height: -0.38 * scale), blur: 0.62 * scale,
                color: color(0x1A065F).withAlphaComponent(0.55).cgColor)
    color(0xB3A2FF).setFill()
    let side = mark.copy() as! NSBezierPath
    side.transform(using: AffineTransform(translationByX: 0, byY: 0.23))
    side.fill()
    g.restoreGState()
    NSGradient(starting: .white, ending: color(0xECE8FF))!.draw(in: mark, angle: 90)
  } else {
    NSColor.white.setFill()
    mark.fill()
  }
  NSGraphicsContext.current = nil
  try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
}
for n in [16, 32, 128, 256, 512] {
  for density in [1, 2] {
    let suffix = density == 2 ? "@2x" : ""
    try render(n * density, "\(CommandLine.arguments[1])/icon_\(n)x\(n)\(suffix).png")
  }
}
