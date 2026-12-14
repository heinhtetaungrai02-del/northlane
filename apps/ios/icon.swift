import Cocoa
import ImageIO
import UniformTypeIdentifiers
// draws the phone icons: the Northlane ridge line on deep blue
let dir = CommandLine.arguments[1]
func draw(_ px: Int, _ name: String) {
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
    let c = NSGraphicsContext.current!.cgContext, s = CGFloat(px) / 1024; c.scaleBy(x: s, y: s)
    let box = CGPath(rect: CGRect(x: 0, y: 0, width: 1024, height: 1024), transform: nil)
    c.addPath(box); c.setFillColor(CGColor(red: 0.06, green: 0.14, blue: 0.23, alpha: 1)); c.fillPath()
    let p = CGMutablePath(); p.addLines(between: [(190, 400), (340, 400), (500, 650), (590, 530), (650, 580), (770, 400), (834, 400)].map { CGPoint(x: $0.0, y: $0.1) })
    c.addPath(p.copy(strokingWithWidth: 50, lineCap: .round, lineJoin: .round, miterLimit: 10)); c.clip()
    let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [CGColor(red: 0.23, green: 0.53, blue: 1, alpha: 1), CGColor(red: 0.13, green: 0.83, blue: 0.93, alpha: 1), CGColor(red: 0.2, green: 0.83, blue: 0.6, alpha: 1)] as CFArray, locations: [0, 0.55, 1])!
    c.drawLinearGradient(g, start: CGPoint(x: 190, y: 0), end: CGPoint(x: 834, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    NSGraphicsContext.restoreGraphicsState()
    try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: dir + "/" + name))
}
draw(1024, "full.png")
// without see-through parts: the App Store does not take icons that have them
let img = NSBitmapImageRep(data: try! Data(contentsOf: URL(fileURLWithPath: dir + "/full.png")))!.cgImage!
let k = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
k.draw(img, in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
let o = CGImageDestinationCreateWithURL(URL(fileURLWithPath: dir + "/icon.png") as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(o, k.makeImage()!, nil); CGImageDestinationFinalize(o)
try! FileManager.default.removeItem(atPath: dir + "/full.png")
