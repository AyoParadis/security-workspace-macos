import AppKit

func color(_ hex:Int) -> NSColor { NSColor(srgbRed:CGFloat(hex>>16)/255,green:CGFloat((hex>>8)&255)/255,blue:CGFloat(hex&255)/255,alpha:1) }
func path(_ points: [(Double,Double)]) -> NSBezierPath {
    let path = NSBezierPath()
    for (i,p) in points.enumerated() {
        let pt = CGPoint(x:p.0,y:1024-p.1)
        if i == 0 { path.move(to:pt) } else { path.line(to:pt) }
    }
    path.close()
    return path
}
func fill(_ shape:NSBezierPath,_ hex:[Int], _ angle:Double) {
    NSGradient(colors:hex.map(color))!.draw(in:shape,angle:angle)
}
for n in [16,32,128,256,512] {
    for zoom in [1,2] {
        let size = n*zoom
        let image = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:size,pixelsHigh:size,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:image)
        let transform = NSAffineTransform()
        transform.scale(by:CGFloat(size)/1024)
        transform.concat()
        let box = NSBezierPath(roundedRect:NSRect(x:100,y:100,width:824,height:824),xRadius:192,yRadius:192)
        NSGraphicsContext.saveGraphicsState()
        let shade = NSShadow()
        shade.shadowOffset = .init(width:0,height:-12)
        shade.shadowBlurRadius = 21
        shade.shadowColor = color(0x001343).withAlphaComponent(0.35)
        shade.set()
        color(0x124ce5).setFill(); box.fill()
        NSGraphicsContext.restoreGraphicsState()
        fill(box,[0x052a98,0x1259eb,0x48aeff],83)
        color(0xbde8ff).withAlphaComponent(0.6).setStroke(); box.lineWidth = 5; box.stroke()
        box.addClip()
        for i in 0...6 {
            let r = CGFloat(350+34*i)
            let arc = NSBezierPath(ovalIn:CGRect(x:512-r,y:512-r,width:r*2,height:r*2))
            arc.lineWidth = 2
            NSColor.white.withAlphaComponent(0.16).setStroke()
            arc.stroke()
        }
        let shield = NSBezierPath()
        shield.move(to:.init(x:512,y:816))
        shield.curve(to:.init(x:781,y:718),controlPoint1:.init(x:614,y:766),controlPoint2:.init(x:667,y:740))
        shield.curve(to:.init(x:512,y:186),controlPoint1:.init(x:796,y:458),controlPoint2:.init(x:736,y:295))
        shield.curve(to:.init(x:243,y:718),controlPoint1:.init(x:288,y:295),controlPoint2:.init(x:228,y:458))
        shield.curve(to:.init(x:512,y:816),controlPoint1:.init(x:357,y:740),controlPoint2:.init(x:410,y:766))
        shield.close()
        fill(shield,[0x9bd5ff,0xffffff],80)
        shield.addClip()
        fill(path([(512,208),(819,295),(810,869),(512,851)]),[0x5d9ff4,0xe7fbff],64)
        fill(path([(235,300),(512,570),(790,296),(512,185)]),[0xb5e0ff,0xffffff],84)
        let check = NSBezierPath()
        check.move(to:.init(x:365,y:526));check.line(to:.init(x:470,y:421)); check.line(to:.init(x:666,y:625))
        check.lineCapStyle = .round; check.lineJoinStyle = .round; check.lineWidth = 68
        color(0x1159db).setStroke(); check.stroke()
        let name = "icon_\(n)x\(n)" + (zoom == 2 ? "@2x" : "") + ".png"
        try image.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/App.iconset/"+name))
        NSGraphicsContext.current = nil
    }
}
