import AppKit
import CoreText

// Coordinates are screen points with origin at the top left.
let W=1080, H=1440
let cs=CGColorSpace(name: CGColorSpace.sRGB)!
let ctx=CGContext(data:nil,width:W,height:H,bitsPerComponent:8,bytesPerRow:4*W,space:cs,
                  bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
typealias D = Double
let out="build/rooftop/"
let ink=0x112e38, muted=0x526367, white=0xffffff
func col(_ rgb:Int,_ a:D=1)->CGColor{
    CGColor(srgbRed:D(rgb>>16)/255, green:D((rgb>>8)&255)/255, blue:D(rgb&255)/255, alpha:a)
}
func state(_ f:()->Void) {ctx.saveGState(); f(); ctx.restoreGState()}
func box(_ x:D,_ y:D,_ w:D,_ h:D,_ r:D,_ color:Int,_ opacity:D=1){
    ctx.setFillColor(col(color,opacity))
    ctx.addPath(CGPath(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerWidth:r,cornerHeight:r,transform:nil))
    ctx.fillPath()
}
func shadow(_ alpha:D,_ radius:D,_ offset:D){
    ctx.setShadow(offset:CGSize(width:0,height:-offset),blur:radius,color:col(0x182654,alpha))
}
var imgs=[String:CGImage]()
func load(_ path:String)->CGImage{
    let source=CGImageSourceCreateWithURL(URL(fileURLWithPath:path) as CFURL,nil)!
    return CGImageSourceCreateImageAtIndex(source,0,[kCGImageSourceShouldCacheImmediately:true] as CFDictionary)!
}

func image(_ name:String,_ x:D,_ y:D,_ width:D,_ angle:D=0,_ sh:D=0){
    let img=imgs[name]!, h=width*D(img.height)/D(img.width)
    if width < 1 {return}
    state {
        ctx.translateBy(x:x,y:y)
        ctx.rotate(by:angle*D.pi/180)
        ctx.scaleBy(x:1,y:-1)
        if sh>0 {shadow(0.19*sh,38*sh,21*sh)}
        ctx.draw(img,in:CGRect(x:-width/2,y:-h/2,width:width,height:h))
    }
}
struct Run {let line: CTLine; let w:D; let baseline:D}
var cache=[String:Run]()
func text(_ s:String,_ x:D,_ y:D,_ size:D,_ color:Int,_ weight:NSFont.Weight = .semibold,_ align:D=0.5,_ tracking:D=0,_ face:String=""){
    let key="\(face)\(s)-\(size)-\(weight.rawValue)-\(color)-\(tracking)"
    if cache[key] == nil {
        let font=NSFont(name:face,size:size) ?? NSFont.systemFont(ofSize:size,weight:weight)
        let str=NSAttributedString(string:s,attributes:[.font:font,.foregroundColor:NSColor(cgColor:col(color))!,.kern:tracking])
        let line=CTLineCreateWithAttributedString(str)
        var a:CGFloat=0,d:CGFloat=0
        let w=CTLineGetTypographicBounds(line,&a,&d,nil)
        cache[key]=Run(line:line,w:w,baseline:(a-d)/2)
    }
    let r=cache[key]!
    state {
        ctx.translateBy(x:x-r.w*align,y:y+r.baseline)
        ctx.scaleBy(x:1,y:-1)
        ctx.textMatrix = .identity
        ctx.textPosition = .zero
        CTLineDraw(r.line,ctx)
    }
}
func place(_ x:D,_ y:D,_ size:D=1,_ angle:D=0,_ drawing:()->Void) {
    state {ctx.translateBy(x:x,y:y);ctx.rotate(by:angle);ctx.scaleBy(x:size,y:size);drawing()}
}
func pen(_ points:[(D,D)],_ color:Int=ink,_ width:D=5,_ fill:Int?=nil) {
    ctx.setLineCap(.round);ctx.setLineJoin(.round)
    ctx.setStrokeColor(col(color));ctx.setLineWidth(width)
    ctx.beginPath()
    for (i,p) in points.enumerated(){
        if i==0 {ctx.move(to:CGPoint(x:p.0,y:p.1))} else {ctx.addLine(to:CGPoint(x:p.0,y:p.1))}
    }
    if let f=fill {ctx.closePath();ctx.setFillColor(col(f));ctx.drawPath(using:.fillStroke)}
    else {ctx.strokePath()}
}
let dest="Launch/小红书-第四篇/天台新版/"
func png(_ img:CGImage,_ file:String){
    let d=CGImageDestinationCreateWithURL(URL(fileURLWithPath:file) as CFURL,"public.png" as CFString,1,nil)!
    CGImageDestinationAddImage(d,img,nil)
    precondition(CGImageDestinationFinalize(d))
}
func screen(_ body:()->Void){
    state{
        ctx.translateBy(x:0,y:D(H));ctx.scaleBy(x:1,y:-1)
        ctx.interpolationQuality = .high
        body()
    }
}
let cream=0xf8f6f0, coral=0xe44721, apricot=0xffbd86, serif="Songti SC Bold"
imgs["cinema"]=load("Tools/Promo/Rooftop/Cinema.png")
func rule(_ x:D,_ y:D,_ w:D,_ color:Int,_ a:D=1,_ thickness:D=2){
    box(x,y,w,thickness,0,color,a)
}
func poster() {
    image("cinema",540,476,1080)
    text("天台放映会",72,132,120,cream,.semibold,0,6,serif)
    rule(78,237,924,cream,0.63)
    text("周六 19:30 开场",76,300,51,cream,.medium,0)
    text("白塔书店 6 楼",1004,301,51,cream,.medium,1)
}
if CommandLine.arguments.contains("--poster") {
    screen {poster()}
    png(ctx.makeImage()!.cropping(to:CGRect(x:0,y:0,width:1080,height:1160))!,out+"poster.png")
    exit(0)
}
for n in ["poster","found","preview"]{imgs[n]=load(out+n+".png")}
func stroke(_ x:D,_ y:D,_ w:D,_ h:D,_ r:D,_ color:Int,_ width:D=2,_ a:D=1) {
    ctx.addPath(CGPath(roundedRect:.init(x:x,y:y,width:w,height:h),cornerWidth:r,cornerHeight:r,transform:nil))
    ctx.setLineWidth(width);ctx.setStrokeColor(col(color,a));ctx.strokePath()
}
func pointer(_ x:D,_ y:D,_ s:D=1){
    place(x,y,s,-0.08){
        shadow(0.25,6,4)
        pen([(0,0),(2,63),(18,48),(31,74),(44,68),(31,42),(53,41)],white,5,0x14171b)
    }
}
func folio(_ n:Int,_ dark:Bool=false){
    let c=dark ? cream:ink
    text("Memora",79,95,42,c,.bold,0,-1.4)
    text("Mac 剪贴板",999,95,31,c,.medium,1)
    rule(80,150,920,c,0.40,1.5)
}
func cover(){
    image("cinema",540,720,1080)
    folio(0,true)
    text("Mac 截图太多？",72,293,116,cream,.semibold,0,-4)
    text("搜图里的字。",70,455,142,cream,.bold,0,-5)
    box(84,602,467,102,51,0x111f29,0.32)
    stroke(84,602,467,102,51,cream,2.5,0.79)
    stroke(126,631,36,36,18,cream,5)
    pen([(158,662),(174,678)],cream,5)
    text("天台",205,653,49,cream,.medium,0)
    box(312,625,3,55,1.5,apricot)
    text("↵",499,652,40,cream,.regular,1)
}
func heading(_ n:Int,_ title:String,_ line:String){
    box(0,0,1080,1440,0,cream)
    folio(n)
    text(title,75,275,87,ink,.semibold,0,-3)
    text(line,80,392,43,muted,.medium,0,-0.8)
}
func footer(_ n:Int,_ s:String){
    rule(80,1269,920,ink,0.29,1.5)
    text(s,80,1337,33,ink,.medium,0)
    text("0\(n)   /   03",998,1338,32,ink,.semibold,1)
}
func first(){
    heading(1,"先截下这张海报","在 Memora 开启记录，按 ⌥⌘A 框选。")
    let w=628.0,h=w*1160/1080
    place(540,841){
        state{shadow(0.18,42,20);box(-w/2,-h/2,w,h,0,white)}
        image("poster",0,0,w)
        for u in [-1.0,1.0]{for v in [-1.0,1.0]{
            let x=u*(w/2+17),y=v*(h/2+17)
            pen([(x-u*47,y),(x,y),(x,y-v*47)],coral,5)
        }}
        pointer(w/2+13,h/2+11,0.8)
    }
    footer(1,"首次截图时，按提示允许屏幕录制。")
}
func second(){
    heading(2,"只记得「天台」？","按 ⇧⌘V 打开 Memora，搜这两个字。")
    let w=920.0, k=w/848, top=492.0, x=80.0
    state {
        shadow(0.12,33,15)
        box(x,top,w,648*k,32*k,white)
    }
    image("found",x+w/2,top+324*k,w)
    stroke(x+17*k,top+24*k,349*k,77*k,38*k,coral,4)
    pointer(x+189*k,top+80*k,0.89)
    footer(2,"只搜已收录的截图，文字在本机识别。")
}
func third(){
    heading(3,"周六晚上七点半。","按 ⌘Y 预览，点「复制文字」，地址也有了。")
    let w=820.0, x=130.0,k=w/972
    let start=319.0,end=1145.0
    let h=(end-start)*k
    let center=843.0
    state {shadow(0.14,35,20);box(x,center-h/2,w,h,24,white)}
    state {
        ctx.addPath(CGPath(roundedRect:CGRect(x:x,y:center-h/2,width:w,height:h),cornerWidth:24,cornerHeight:24,transform:nil));ctx.clip()
        image("preview",540,center-h/2+(580-start)*k,w)
    }
    let b=center-h/2+(737-start)*k
    stroke(x+769*k,b-7,174*k,62*k,12,coral,4)
    pointer(x+899*k,b+35,0.89)
    footer(3,"发给朋友前，记得核对一下时间和地址。")
}
for (i,body) in [cover,first,second,third].enumerated(){
    screen(body)
    let art=ctx.makeImage()!
    let name=["封面","截图","搜索","复制文字"][i]
    png(art,out+"page\(i).png")
    png(art,dest+"图文/0\(i+1)-"+name+".png")
}
