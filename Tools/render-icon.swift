// Renders the Jitouch icons from the "Ji" glyph in Mukta Mahee Bold:
//  - the menu bar template images logosmall / logosmalloff (18 pt at 1x and 2x) into the asset catalog,
//  - the "Ji" glyph layer (Ji.svg) of the Icon Composer document AppIcon.icon, which Xcode turns into the
//    dock icon with its light, dark, tinted and clear variants (icon.json there is edited by hand or in Icon Composer).
// Usage: swift render-icon.swift <Media.xcassets> <AppIcon.icon>  (Tools/make-icons.sh runs it)
import AppKit
import CoreText

let size: CGFloat = 1024  // design space; everything below is in 1024-pt units
let assetsDir = CommandLine.arguments[1]
let iconDoc = CommandLine.arguments[2]

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255,
            green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

// "Ji" in Mukta Mahee Bold, scaled so its ink box is `height` of `body` and centered in it.
func jiPath(in body: CGRect, height: CGFloat, nudge: CGFloat = 0) -> CGPath {
    let font = CTFontCreateWithName("MuktaMahee-Bold" as CFString, 600, nil)
    precondition((CTFontCopyPostScriptName(font) as String) == "MuktaMahee-Bold", "Mukta Mahee Bold not found")
    let attr = NSAttributedString(string: "Ji", attributes: [.font: font, .kern: 10])
    let line = CTLineCreateWithAttributedString(attr)
    let glyphPath = CGMutablePath()
    for run in CTLineGetGlyphRuns(line) as! [CTRun] {
        let n = CTRunGetGlyphCount(run)
        var glyphs = [CGGlyph](repeating: 0, count: n)
        var pos = [CGPoint](repeating: .zero, count: n)
        CTRunGetGlyphs(run, CFRange(location: 0, length: n), &glyphs)
        CTRunGetPositions(run, CFRange(location: 0, length: n), &pos)
        for i in 0..<n {
            if let gp = CTFontCreatePathForGlyph(font, glyphs[i], nil) {
                glyphPath.addPath(gp, transform: CGAffineTransform(translationX: pos[i].x, y: pos[i].y))
            }
        }
    }
    let scale = body.height * height / glyphPath.boundingBoxOfPath.height
    var t = CGAffineTransform(scaleX: scale, y: scale)
    let scaled = glyphPath.copy(using: &t)!
    let ink = scaled.boundingBoxOfPath
    var move = CGAffineTransform(translationX: body.midX - ink.midX, y: body.midY - ink.midY + nudge)
    return scaled.copy(using: &move)!
}

let cs = CGColorSpace(name: CGColorSpace.sRGB)!

// Menu bar template image: bare "Ji" glyph, 18 pt square, no container (like other menu bar extras).
// The "off" variant adds an SF Symbols-style slash with a cut-out gap around it.
func renderMenuBar(_ scale: Int, slashed: Bool) -> Data {
    let pt: CGFloat = 18, px = Int(pt) * scale
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8,
                        bytesPerRow: 0, space: cs,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    let box = CGRect(x: 0, y: 0, width: pt, height: pt)
    ctx.setFillColor(rgb(0x000000))
    ctx.setStrokeColor(rgb(0x000000))
    ctx.addPath(jiPath(in: box, height: 15.0 / pt))
    ctx.fillPath()
    if slashed {
        let from = CGPoint(x: 2.5, y: pt - 1.5), to = CGPoint(x: pt - 2.5, y: 1.5)
        ctx.setLineCap(.round)
        ctx.setBlendMode(.clear)
        ctx.setLineWidth(3.9)
        ctx.strokeLineSegments(between: [from, to])
        ctx.setBlendMode(.normal)
        ctx.setLineWidth(1.5)
        ctx.strokeLineSegments(between: [from, to])
    }
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    rep.size = NSSize(width: pt, height: pt)
    return rep.representation(using: .png, properties: [:])!
}

for (name, slashed) in [("logosmall", false), ("logosmalloff", true)] {
    let dir = URL(fileURLWithPath: assetsDir).appendingPathComponent("\(name).imageset")
    for (scale, suffix) in [(1, ""), (2, "@2x")] {  // Macs use 1x and 2x only
        try! renderMenuBar(scale, slashed: slashed).write(to: dir.appendingPathComponent("\(name)\(suffix).png"))
    }
}

// Icon Composer layer: the glyph as an SVG path on the 1024 pt canvas (y flipped for SVG).
func svgPath(_ path: CGPath) -> String {
    var d = ""
    func f(_ p: CGPoint) -> String { String(format: "%.2f %.2f", p.x, size - p.y) }
    path.applyWithBlock { e in
        let pts = e.pointee.points
        switch e.pointee.type {
        case .moveToPoint: d += "M\(f(pts[0]))"
        case .addLineToPoint: d += "L\(f(pts[0]))"
        case .addQuadCurveToPoint: d += "Q\(f(pts[0])) \(f(pts[1]))"
        case .addCurveToPoint: d += "C\(f(pts[0])) \(f(pts[1])) \(f(pts[2]))"
        case .closeSubpath: d += "Z"
        @unknown default: break
        }
    }
    return d
}
let canvas = CGRect(x: 0, y: 0, width: size, height: size)
let svg = """
<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
<path fill="#ffffff" fill-rule="nonzero" d="\(svgPath(jiPath(in: canvas, height: 0.60, nudge: -4)))"/>
</svg>

"""
let assets = URL(fileURLWithPath: iconDoc).appendingPathComponent("Assets")
try! FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
try! svg.write(to: assets.appendingPathComponent("Ji.svg"), atomically: false, encoding: .utf8)
print("wrote \(iconDoc)/Assets/Ji.svg")
