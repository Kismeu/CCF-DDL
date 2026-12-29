import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// A single hourglass silhouette with optical corrections for the smaller Dock
// and Finder representations. All geometry uses a 1024 × 1024 design grid.
let base = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)

func rgb(_ value: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((value >> 16) & 255) / 255,
            green: CGFloat((value >> 8) & 255) / 255,
            blue: CGFloat(value & 255) / 255, alpha: alpha)
}
func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
    CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
}
func render(_ pixels: Int, to url: URL) {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let canvas = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                           space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let s = CGFloat(pixels) / 1024
    let small = pixels <= 32
    let fine = pixels >= 128
    canvas.translateBy(x: 0, y: CGFloat(pixels))
    canvas.scaleBy(x: s, y: -s)
    canvas.setLineCap(.round)
    canvas.setLineJoin(.round)
    func fill(_ path: CGPath, _ color: CGColor) {
        canvas.setFillColor(color)
        canvas.addPath(path)
        canvas.fillPath()
    }
    func stroke(_ path: CGPath, _ color: CGColor, _ width: CGFloat) {
        canvas.setLineWidth(width)
        canvas.setStrokeColor(color)
        canvas.addPath(path)
        canvas.strokePath()
    }
    func clipped(_ shape: CGPath, draw: () -> Void) {
        canvas.saveGState()
        canvas.addPath(shape)
        canvas.clip()
        draw()
        canvas.restoreGState()
    }
    func linear(_ shape: CGPath, _ colors: [CGColor], _ a: CGPoint, _ b: CGPoint, stops: [CGFloat]? = nil) {
        clipped(shape) {
            let grad = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: stops)!
            canvas.drawLinearGradient(grad, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
    }
    func light(_ point: CGPoint, _ radius: CGFloat, _ color: UInt32, _ strength: CGFloat) {
        let grad = CGGradient(colorsSpace: space, colors: [rgb(color,strength), rgb(color,0)] as CFArray, locations: nil)!
        canvas.drawRadialGradient(grad, startCenter: point, startRadius: 0,
                                  endCenter: point, endRadius: radius, options: [])
    }
    func shadow(_ path: CGPath, _ amount: CGFloat, _ blur: CGFloat, _ color: CGColor) {
        canvas.saveGState()
        canvas.setShadow(offset: CGSize(width: 0, height: -amount * s), blur: blur * s, color: color)
        fill(path,color)
        canvas.restoreGState()
    }
    let tile = rounded(100, 100, 824, 824, 188)
    shadow(tile, 13, 28, rgb(0x101247,0.52))
    linear(tile, [rgb(0x328DFF), rgb(0x2755EE), rgb(0x4936D6), rgb(0x6F2CD0)],
           pt(280,95), pt(721,933), stops: [0,0.37,0.69,1])
    clipped(tile) {
        light(pt(165,100),478,0x65EEFF,0.55)
        light(pt(897,889),510,0xEA67FD,0.40)
        light(pt(591,430),375,0x4423B0,0.34)
        if fine {
            stroke(tile,rgb(0xE1F9FF,0.6),6)
            let lip = rounded(107,106,810,812,182)
            stroke(lip,rgb(0xFFFFFF,0.16),7)
        }
    }

    // One continuous path for the two glass bulbs, with a generous neck so
    // the mark remains legible when the system uses the 16-point version.
    func vessel(inset: CGFloat) -> CGPath {
        let edge = 308 + inset
        let waist: CGFloat = 512 - (inset > 0 ? 10 : (small ? 61 : 43))
        let p = CGMutablePath()
        p.move(to: pt(edge,261))
        p.addLine(to: pt(edge,308))
        p.addCurve(to: pt(waist,512), control1: pt(edge,435), control2: pt(waist,449))
        p.addCurve(to: pt(edge,716), control1: pt(waist,575), control2: pt(edge,589))
        p.addLine(to: pt(edge,763))
        p.addLine(to: pt(1024-edge,763))
        p.addLine(to: pt(1024-edge,716))
        p.addCurve(to: pt(1024-waist,512), control1: pt(1024-edge,589), control2: pt(1024-waist,575))
        p.addCurve(to: pt(1024-edge,308), control1: pt(1024-waist,449), control2: pt(1024-edge,435))
        p.addLine(to: pt(1024-edge,261))
        p.closeSubpath()
        return p
    }

    let glass = vessel(inset: 0)
    let chamber = vessel(inset: small ? 50 : 32)
    shadow(glass,23,35,rgb(0x111363,0.48))
    linear(glass,[rgb(0xBDDBFF),rgb(0xFFFFFF),rgb(0xF8FBFF),rgb(0xE6F4FF),rgb(0xA5C4FF),rgb(0xF9FBFF)],
           pt(308,0),pt(716,0),stops:[0,0.11,0.35,0.64,0.90,1])
    linear(chamber,[rgb(0x3560C4),rgb(0x86C6FF),rgb(0xC1E9FF),rgb(0x92B7FF),rgb(0x5E53CA)],
           pt(512,271),pt(512,754),stops:[0,0.21,0.49,0.69,1])
    clipped(chamber) {
        light(pt(602,351),154,0xF2FEFF,0.48)
        light(pt(427,650),184,0xEDEFFF,0.61)
        light(pt(632,648),144,0xB8A7FF,0.56)
        let upper = CGMutablePath()
        let line: CGFloat = small ? 341 : 355
        upper.move(to: pt(310,line))
        upper.addCurve(to: pt(714,line),control1: pt(437,line-18), control2: pt(585,line+42))
        upper.addLine(to: pt(714,496))
        upper.addLine(to: pt(310,496))
        upper.closeSubpath()
        linear(upper,[rgb(0xFFE092),rgb(0xFFAD32),rgb(0xFF6A17)],pt(432,341),pt(558,490))
        if !small {
            let meniscus = CGMutablePath()
            meniscus.move(to: pt(310,line))
            meniscus.addCurve(to: pt(714,line),control1: pt(437,line-18),control2:pt(585,line+42))
            stroke(meniscus,rgb(0xFFF6C0,0.86),6)
        }
        linear(rounded(503,482,18,154,8), [rgb(0xFF871D),rgb(0xFFB72D),rgb(0xFFE580)], pt(512,482),pt(512,619))
        let sand = CGMutablePath()
        sand.move(to: pt(300,704))
        sand.addCurve(to: pt(512,615),control1: pt(421,693),control2:pt(473,615))
        sand.addCurve(to: pt(724,704),control1: pt(551,615),control2:pt(611,693))
        sand.addLine(to: pt(730,795))
        sand.addLine(to: pt(300,795))
        sand.closeSubpath()
        linear(sand,[rgb(0xFFF39A),rgb(0xFFD153),rgb(0xFF9C1D),rgb(0xF66B1B)],
               pt(423,608),pt(547,772),stops:[0,0.35,0.64,1])
        if fine {
            let crest = CGMutablePath()
            crest.move(to:pt(300,704))
            crest.addCurve(to:pt(512,615),control1:pt(421,693),control2:pt(473,615))
            crest.addCurve(to:pt(724,704),control1:pt(551,615),control2:pt(611,693))
            stroke(crest,rgb(0xFFF5BC,0.8),5)
            let gleam = CGMutablePath()
            gleam.move(to:pt(360,282))
            gleam.addCurve(to:pt(399,396),control1:pt(359,330),control2:pt(366,360))
            stroke(gleam,rgb(0xFFFFFF,0.53),14)
            let gleam2 = CGMutablePath()
            gleam2.move(to:pt(412,607))
            gleam2.addCurve(to:pt(363,704),control1:pt(377,635),control2:pt(363,670))
            stroke(gleam2,rgb(0xFFFFFF,0.45),12)
            stroke(chamber,rgb(0x415999,0.28),5)
        }
    }
    if !small { stroke(glass,rgb(0xF9FFFF,0.88),5) }

    // Pearl rails with soft lower lips and a single top specular edge.
    let barHeight: CGFloat = small ? 78 : 63
    for y in [CGFloat(246), 778] {
        let top = y - barHeight / 2
        let rail = rounded(267,top,490,barHeight,barHeight/2)
        shadow(rail,8,14,rgb(0x16115B,0.45))
        linear(rail,[rgb(0xFFFFFF),rgb(0xFFFFFF),rgb(0xE5F0FF),rgb(0xB4C6F7)],
               pt(512,top),pt(512,top+barHeight),stops:[0,0.35,0.78,1])
        if fine {
            let highlight = rounded(289,top+4,446,6,3)
            fill(highlight,rgb(0xFFFFFF,0.92))
            stroke(rail,rgb(0xFFFFFF,0.85),2)
        }
    }
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest,canvas.makeImage()!,nil)
    precondition(CGImageDestinationFinalize(dest))
}

for n in [16,32,128,256,512] {
    render(n,to:base.appendingPathComponent("icon_\(n)x\(n).png"))
    render(n*2,to:base.appendingPathComponent("icon_\(n)x\(n)@2x.png"))
}
