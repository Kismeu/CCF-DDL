import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Draw at every target resolution from the same vector geometry.
let base = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
func rgb(_ x: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((x >> 16) & 255) / 255,
            green: CGFloat((x >> 8) & 255) / 255, blue: CGFloat(x & 255) / 255, alpha: alpha)
}
func render(_ pixels: Int, to url: URL) {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                        bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let s = CGFloat(pixels) / 1024
    ctx.scaleBy(x: s, y: s)
    func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
        CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }
    func fill(_ path: CGPath, _ color: CGColor) {
        ctx.addPath(path); ctx.setFillColor(color); ctx.fillPath()
    }
    func gradient(_ path: CGPath, _ colors: [CGColor], _ start: CGPoint, _ end: CGPoint) {
        ctx.saveGState()
        ctx.addPath(path); ctx.clip()
        ctx.drawLinearGradient(CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!,
                               start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }
    let tile = rounded(CGRect(x: 100, y: 100, width: 824, height: 824), 190)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12 * s), blur: 27 * s, color: rgb(0x132442, alpha: 0.24))
    fill(tile, rgb(0xFFFFFF))
    ctx.restoreGState()
    gradient(tile, [rgb(0xFFFFFF),rgb(0xECF3FF)], CGPoint(x: 512,y: 710), CGPoint(x: 512,y: 56))
    ctx.saveGState()
    ctx.addPath(tile); ctx.clip()
    gradient(rounded(CGRect(x: 90, y: 670, width: 845, height: 265), 0),
             [rgb(0x428CFF),rgb(0x1443C6)], CGPoint(x: 210,y: 956), CGPoint(x: 770,y: 627))
    ctx.restoreGState()
    for x: CGFloat in [310, 714] {
        fill(rounded(CGRect(x: x - 35, y: 753, width: 70, height: 120), 35), rgb(0x082E99, alpha: 0.42))
        gradient(rounded(CGRect(x: x - 27, y: 770, width: 54, height: 100), 27),
                 [rgb(0xFFFFFF),rgb(0xD9E8FF)], CGPoint(x:x,y:870), CGPoint(x:x,y:770))
    }
    let center = CGPoint(x: 512, y: 389)
    func arc(_ a: CGFloat, _ b: CGFloat, _ color: CGColor) {
        ctx.setLineWidth(pixels <= 32 ? 67 : 55)
        ctx.setStrokeColor(color)
        ctx.setLineCap(.round)
        ctx.addArc(center: center, radius: 190, startAngle: a * .pi / 180, endAngle: b * .pi / 180, clockwise: false)
        ctx.strokePath()
    }
    arc(91, 363, rgb(0x205ED7))
    arc(25, 66, rgb(0x05AC94))
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.setLineWidth(pixels <= 32 ? 52 : 42)
    ctx.setStrokeColor(rgb(0x142C58))
    ctx.move(to: CGPoint(x: 512, y: 497))
    ctx.addLine(to: center)
    ctx.addLine(to: CGPoint(x: 595, y: 342))
    ctx.strokePath()
    let image = ctx.makeImage()!
    let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    precondition(CGImageDestinationFinalize(destination))
}
for n in [16, 32, 128, 256, 512] {
    render(n, to: base.appendingPathComponent("icon_\(n)x\(n).png"))
    render(n * 2, to: base.appendingPathComponent("icon_\(n)x\(n)@2x.png"))
}
