import AppKit

func catalog(_ folder: String, _ fields: [String:Any] = [:]) {
    var object = fields
    object["info"] = ["version":1, "author":"xcode"]
    try! FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    try! JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted,.sortedKeys])
        .write(to: URL(fileURLWithPath: folder + "/Contents.json"))
}
func paint(_ name: String, _ w: Int, _ h: Int, mode: String) {
    let image = NSBitmapImageRep(bitmapDataPlanes:nil, pixelsWide:w, pixelsHigh:h, bitsPerSample:8, samplesPerPixel:4,
                                 hasAlpha:true, isPlanar:false, colorSpaceName:.deviceRGB, bytesPerRow:0, bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:image)
    let ctx = NSGraphicsContext.current!.cgContext
    let size = CGFloat(h)
    ctx.translateBy(x: CGFloat(w)/2, y: size/2)
    ctx.scaleBy(x:size/100, y:size/100)
    func color(_ code: Int) -> CGColor {
        CGColor(red:CGFloat(code >> 16)/255,green:CGFloat((code >> 8) & 255)/255,blue:CGFloat(code & 255)/255,alpha:1)
    }
    func gradient(_ a: Int, _ b: Int, _ s: CGPoint, _ e: CGPoint) {
        let gradient = CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:[color(a),color(b)] as CFArray,locations:[0,1])!
        ctx.drawLinearGradient(gradient,start:s,end:e,options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
    }
    if mode == "mac" {
        ctx.addPath(CGPath(roundedRect:CGRect(x:-42,y:-42,width:84,height:84),cornerWidth:20,cornerHeight:20,transform:nil))
        ctx.clip()
    }
    if mode != "front" && mode != "middle" {
        gradient(0x17485B,0x111332,CGPoint(x:-35,y:47),CGPoint(x:31,y:-50))
    }
    if mode != "back" {
        if mode == "mac" { ctx.scaleBy(x:0.86,y:0.86) }
        for i in 0...1 {
            if mode == "front" && i == 0 || mode == "middle" && i == 1 { continue }
            ctx.saveGState()
            ctx.translateBy(x: -29 + CGFloat(i)*17, y: 0)
            ctx.move(to: CGPoint(x:0,y:24))
            ctx.addQuadCurve(to: CGPoint(x:8,y:29),control: CGPoint(x:0,y:34))
            ctx.addLine(to: CGPoint(x:43,y:5))
            ctx.addQuadCurve(to: CGPoint(x:43,y:-5),control: CGPoint(x:51,y:0))
            ctx.addLine(to: CGPoint(x:8,y:-29))
            ctx.addQuadCurve(to: CGPoint(x:0,y:-24),control: CGPoint(x:0,y:-34))
            ctx.closePath()
            ctx.clip()
            gradient(i == 0 ? 0x78FDE5 : 0xF1FFFB, i == 0 ? 0x0882AC : 0x54E8BF,
                     CGPoint(x:2,y:28),CGPoint(x:19,y:-28))
            ctx.restoreGState()
        }
    }
    NSGraphicsContext.restoreGraphicsState()
    try! image.representation(using:.png, properties:[:])!.write(to: URL(fileURLWithPath:name))
}

let mac = "Resources/Mac.xcassets"
catalog(mac)
let icons = mac + "/AppIcon.appiconset"
var entries = [[String:String]]()
for width in [16,32,128,256,512] {
    for scale in 1...2 {
        let filename = "icon-\(width)@\(scale)x.png"
        entries.append(["idiom":"mac","size":"\(width)x\(width)","scale":"\(scale)x","filename":filename])
    }
}
catalog(icons, ["images":entries])
for width in [16,32,128,256,512] {
    for scale in 1...2 {
        paint(icons+"/icon-\(width)@\(scale)x.png", width*scale, width*scale, mode:"mac")
    }
}
let tv = "Resources/TV.xcassets"
catalog(tv)
let brand = tv + "/TVIcon.brandassets"
var assets = [[String:String]]()
for (name, w, h, role) in [("Small",400,240,"primary-app-icon"),("Large",1280,768,"primary-app-icon"),
                            ("Shelf",1920,720,"top-shelf-image"),("Wide",2320,720,"top-shelf-image-wide")] {
    let icon = name == "Small" || name == "Large"
    let file = name + (icon ? ".imagestack" : ".imageset")
    let folder = brand + "/" + file
    assets.append(["idiom":"tv","role":role,"size":"\(w)x\(h)","filename":file])
    let layers = icon ? ["front","middle","back"] : ["shelf"]
    if icon { catalog(folder, ["layers": layers.map { ["filename":$0+".imagestacklayer"] }]) }
    for mode in layers {
        let layer = folder + "/" + mode + ".imagestacklayer"
        if icon { catalog(layer) }
        let contents = icon ? layer + "/Content.imageset" : folder
        let scales = name == "Large" ? [1] : [1,2]
        catalog(contents, ["images":scales.map { ["idiom":"tv","scale":"\($0)x","filename":"image-\($0).png"] }])
        for scale in scales { paint(contents + "/image-\(scale).png",w*scale,h*scale,mode:mode) }
    }
}
catalog(brand,["assets":assets])
