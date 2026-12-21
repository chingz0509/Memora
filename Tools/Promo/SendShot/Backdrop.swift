import AppKit
let folder=NSWorkspace.shared.icon(for:.folder)
let buf=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:208,pixelsHigh:208,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:buf)
folder.draw(in:NSRect(x:0,y:0,width:208,height:208))
NSGraphicsContext.restoreGraphicsState()
try buf.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"build/send-shot/folder.png"))
