import AppKit
import CoreText

// Coordinates are screen points with origin at the top left.
let W=1080, H=1440, fps=30
let cs=CGColorSpace(name: CGColorSpace.sRGB)!
let ctx=CGContext(data:nil,width:W,height:H,bitsPerComponent:8,bytesPerRow:4*W,space:cs,
                  bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
typealias D = Double
let out="build/send-shot/"
let ink=0x1c1c20, blue=0x146df8, muted=0x595745, white=0xffffff
let tau=2*D.pi
func col(_ rgb:Int,_ a:D=1)->CGColor{
    CGColor(srgbRed:D(rgb>>16)/255, green:D((rgb>>8)&255)/255, blue:D(rgb&255)/255, alpha:a)
}
func clamp(_ x:D)->D { max(0,min(1,x)) }
func mix(_ a:D,_ b:D,_ u:D)->D {a+(b-a)*u}
func smooth(_ x:D)->D {let k=clamp(x); return k*k*k*(10+k*(6*k-15))}
func ramp(_ t:D,_ a:D,_ b:D)->D {smooth((t-a)/(b-a))}
func pop(_ x:D)->D {let t=clamp(x); return 1-exp(-6.6*t)*cos(8*t)}
func state(_ f:()->Void) {ctx.saveGState(); f(); ctx.restoreGState()}
func group(_ a:D,_ f:()->Void){
    if a<=0.001 {return}
    if a>=0.999 { f();return }
    state {ctx.setAlpha(a);ctx.beginTransparencyLayer(auxiliaryInfo:nil);f();ctx.endTransparencyLayer()}
}
func box(_ x:D,_ y:D,_ w:D,_ h:D,_ r:D,_ color:Int,_ opacity:D=1){
    ctx.setFillColor(col(color,opacity))
    ctx.addPath(CGPath(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerWidth:r,cornerHeight:r,transform:nil))
    ctx.fillPath()
}
func shadow(_ alpha:D,_ radius:D,_ offset:D){
    ctx.setShadow(offset:CGSize(width:0,height:-offset),blur:radius,color:col(0x041322,alpha))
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
func text(_ s:String,_ x:D,_ y:D,_ size:D,_ color:Int,_ weight:NSFont.Weight = .semibold,_ align:D=0.5,_ tracking:D=0){
    let key="\(s)-\(size)-\(weight.rawValue)-\(color)-\(tracking)"
    if cache[key] == nil {
        let font=NSFont.systemFont(ofSize:size,weight:weight)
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
imgs["icon"]=load("docs/assets/favicon-128.png")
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
func oval(_ x:D,_ y:D,_ rx:D,_ ry:D,_ c:Int,_ stroke:D=0){
    let r=CGRect(x:x-rx,y:y-ry,width:rx*2,height:ry*2)
    ctx.setFillColor(col(c));ctx.fillEllipse(in:r)
    if stroke>0 {ctx.setStrokeColor(col(ink));ctx.setLineWidth(stroke);ctx.strokeEllipse(in:r)}
}
func curve(_ points:[D],_ c:Int=ink,_ w:D=5,_ fill:Int?=nil) {
    ctx.setLineCap(.round);ctx.setLineJoin(.round);ctx.setStrokeColor(col(c));ctx.setLineWidth(w)
    ctx.beginPath();ctx.move(to:.init(x:points[0],y:points[1]))
    for i in stride(from:2,to:points.count,by:6) {
        ctx.addCurve(to:.init(x:points[i+4],y:points[i+5]),control1:.init(x:points[i],y:points[i+1]),control2:.init(x:points[i+2],y:points[i+3]))
    }
    if let f=fill {ctx.closePath();ctx.setFillColor(col(f));ctx.drawPath(using:.fillStroke)}
    else {ctx.strokePath()}
}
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
let warm=0xfffdf4, red=0xe64129
var randomState:UInt64=902
func random()->D{
    randomState=randomState &* 6364136223846793005 &+ 1
    return D(randomState>>32)/4294967296.0
}
func stroke(_ points:[D],_ color:Int=blue,_ w:D=8) {
    let p=CGMutablePath()
    p.move(to:CGPoint(x:points[0],y:points[1]))
    var i=2
    while i+5<points.count {
        p.addCurve(to:.init(x:points[i+4],y:points[i+5]),control1:.init(x:points[i],y:points[i+1]),control2:.init(x:points[i+2],y:points[i+3]))
        i+=6
    }
    for n in 0...3 {
        state {
            ctx.translateBy(x:(random()-0.5)*w*0.14,y:(random()-0.5)*w*0.19)
            ctx.addPath(p);ctx.setLineCap(.round);ctx.setLineJoin(.round)
            ctx.setLineWidth(w*(0.86+0.16*random()))
            ctx.setStrokeColor(col(color,n==0 ? 0.92:0.62));ctx.strokePath()
        }
    }
}
func loop(_ x:D,_ y:D,_ w:D,_ h:D,_ a:D,_ color:Int=red,_ line:D=6){
    place(x,y,1,a){
        ctx.scaleBy(x:w/100,y:h/70)
        stroke([32,-23,8,-42,-50,-35,-50,-2,-50,32,-1,41,33,27,70,12,51,-40,-15,-30],color,line*100/w)
    }
}
func pointer(_ x:D,_ y:D,_ s:D=1){
    place(x,y,s,-0.085){
        shadow(0.2,7,4)
        pen([(0,0),(2,63),(18,48),(31,74),(44,68),(31,42),(53,41)],white,5,ink)
    }
}
func arrow(_ p:[D],_ c:Int=blue){
    stroke(p,c,6)
    let n=p.count, x=p[n-2],y=p[n-1],a=atan2(y-p[n-3],x-p[n-4])
    place(x,y,1,a){
        stroke([-29,-14,-19,-12,-11,-7,0,0,-12,5,-20,11,-31,16],c,6)
    }
}
func clip(_ x:D,_ y:D,_ w:D,_ h:D,_ r:D=0){
    ctx.addPath(CGPath(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerWidth:r,cornerHeight:r,transform:nil));ctx.clip()
}
func reveal(_ p:D,_ body:()->Void){group(clamp(p)){place(0,(1-p)*35){body()}}}
func rule(_ x:D,_ y:D,_ w:D,_ p:D,_ c:Int=blue){
    if p<0.001 {return}
    state {
        clip(x-10,y-35,(w+20)*p,90)
        stroke([x,y,x+w*0.19,y-14,x+w*0.74,y-12,x+w,y-5],c,8)
        stroke([x+w*0.46,y+9,x+w*0.63,y+2,x+w*0.81,y+4,x+w*0.86,y+4],c,3.5)
    }
}
func key(_ name:String,_ x:D,_ y:D,_ strike:D){
    let symbol=["command":"⌘","shift":"⇧","control":"⌃","option":"⌥","return":"↩"][name]
    let w:D=symbol == nil ? 134:193
    let h:D=133
    let on=strike>0.04
    let face=on ? blue:0xfffefa
    place(x,y){
        state {shadow(0.21,16,9);box(-w/2,-h/2+11,w,h,24,0xb9b9b9)}
        box(-w/2,-h/2+9,w,h,24,on ? 0x102b84:0xd0d0d2)
        place(0,9*strike) {
            box(-w/2,-h/2,w,h,23,on ? blue:0xe2e0d9)
            box(2-w/2,2-h/2,w-4,h-5,21,face)
            let c=on ? white:ink
            if let sym=symbol {
                text(sym,w/2-23,-24,45,c,.medium,1)
                text(name,19-w/2,31,29,c,.medium,0,-0.65)
            } else {text(name,0,-1,62,c,.medium)}
        }
    }
}
func keys(_ names:[String],_ t:D,_ strikes:[D],_ y:D=1158,_ scale:D=1){
    let ww=names.map{$0.count>1 ? 193.0 : 134.0}
    let width=ww.reduce(0,+)+18*D(names.count-1)
    place(540,y,scale) {
        var x = -width/2
        for (i,name) in names.enumerated(){
            var p:D=0
            for at in strikes {
                let delta=t-at+(D(names.count-1-i)*0.052)
                p=max(p,ramp(delta,-0.057,0.015)*(1-ramp(delta,0.18,0.32)))
            }
            key(name,x+ww[i]/2,0,p)
            x += ww[i]+18
        }
    }
}
func mouse(_ x:D,_ y:D,_ t:D,_ press:D){
    let p=ramp(t,press,press+0.45)
    if p>0 && p<1 {
        ctx.setStrokeColor(col(blue,(1-p)*0.9));ctx.setLineWidth(5)
        let radius=11+53*p
        ctx.strokeEllipse(in:CGRect(x:x-radius,y:y-radius,width:2*radius,height:2*radius))
    }
    pointer(x,y,0.87-0.18*ramp(t,press-0.07,press)+0.18*ramp(t,press,press+0.16))
}
let dest=ProcessInfo.processInfo.environment["MEMORA_OUTPUT"] ?? "Launch/小红书-第四篇/截图发微信/"
let total=17
let style=ProcessInfo.processInfo.environment["MEMORA_DESK"] ?? "native"
let daylight=style=="linen"
let honey=daylight ? 0x1c59a7:0xffe39e
let dockNames=["finder","safari","chat","photos","notes","mail","memora","settings"]
for key in dockNames+["web","history","wide","region","first","before","pasted","folder"]{imgs[key]=load(out+key+".png")}
for (key,path) in ["fuji":"Resources/Fuji.png","notesPage":"Tools/Promo/CatNotes/Inputs/note.png","photo":"Resources/Enoden.png","list":"docs/assets/select-compact.jpg","site":"docs/assets/browse.jpg","help":"docs/assets/panel-dark.jpg"] {imgs[key]=load(path)}
let toast=try! String(contentsOfFile:out+"toast.txt",encoding:.utf8)
if let sf=NSImage(contentsOfFile:"/Applications/Safari.app/Contents/Resources/AppIconUpdated.icns") {
    var bounds=NSRect(x:0,y:0,width:128,height:128)
    if let ic=sf.cgImage(forProposedRect:&bounds,context:nil,hints:nil){imgs["safari"]=ic}
}
let files=["fuji","list","notesPage","site","region","help","first","photo","web","before","notesPage","fuji"]
for key in Set(files){
    let base=imgs[key]!,w=270,h=w*base.height/base.width
    let c=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:0,space:cs,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high
    c.draw(base,in:.init(x:0,y:0,width:w,height:h))
    imgs["tn"+key]=c.makeImage()!
}
func wash(_ colors:[Int],_ stops:[CGFloat],_ p:CGPoint,_ q:CGPoint){
    let grad=CGGradient(colorsSpace:cs,colors:colors.map{col($0)} as CFArray,locations:stops)!
    ctx.drawLinearGradient(grad,start:p,end:q,options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
}
func atmosphere(_ x:D,_ y:D,_ radius:D,_ color:Int,_ opacity:D){
    let g=CGGradient(colorsSpace:cs,colors:[col(color,opacity),col(color,0)] as CFArray,locations:[0,1])!
    ctx.drawRadialGradient(g,startCenter:CGPoint(x:x,y:y),startRadius:0,endCenter:CGPoint(x:x,y:y),endRadius:radius,options:[])
}
func sweep(_ points:[D],_ palette:[Int],_ p:CGPoint,_ q:CGPoint){
    state{
        ctx.beginPath()
        ctx.move(to:.init(x:points[0],y:points[1]))
        for i in stride(from:2,to:points.count,by:6){
            ctx.addCurve(to:.init(x:points[i+4],y:points[i+5]),control1:.init(x:points[i],y:points[i+1]),control2:.init(x:points[i+2],y:points[i+3]))
        }
        ctx.addLine(to:.init(x:1100,y:1500));ctx.addLine(to:.init(x:-20,y:1500))
        ctx.closePath();ctx.clip()
        wash(palette,[0,0.4,1],p,q)
    }
}
func ridge(_ y:D,_ index:Int,_ color:Int,_ base:Int) {
    var ripple=0.0
    state{
        ctx.beginPath();ctx.move(to:.init(x:-1,y:970))
        for i in 0...1081{
            let x=D(i)
            ripple=0.83*ripple+(random()-0.5)*1.35
            let h=sin(x/34+Double(index)*14)*2.7+sin(x/10.5)*0.83+sin(x/81)*4.3
            let rise:D
            switch index {
            case 1: rise=116*exp(-pow((x-1080)/340,2))+41*exp(-pow((x-431)/160,2))+63*exp(-pow((x-116)/240,2))
            case 2: rise=115*exp(-pow((x+10)/340,2))+17*exp(-pow((x-470)/154,2))+65*exp(-pow((x-1015)/215,2))
            default: rise=132*exp(-pow((x+40)/305,2))+28*exp(-pow((x-1090)/218,2))
            }
            ctx.addLine(to:.init(x:x,y:y-rise+h+ripple))
        }
        ctx.addLine(to:.init(x:1080,y:970));ctx.closePath();ctx.clip()
        wash([color,base],[0,1],CGPoint(x:0,y:y-131),CGPoint(x:0,y:958))
    }
}
func bay(){
    wash([0x25456d,0x416d95,0x8eaec1,0xd2c9b9,0xffdfbd],[0,0.43,0.76,0.925,1],.zero,.init(x:0,y:953))
    atmosphere(827,930,587,0xffd1a8,0.36)
    for _ in 0..<450 {
        let x=random()*1130-50,y=706+random()*210
        ctx.setFillColor(col(0xffefd9,0.038*random()))
        ctx.fillEllipse(in:.init(x:x,y:y,width:400*random(),height:random()*4))
    }
    oval(811,726,42,42,0xfff2d2)
    ridge(908,1,0x8399af,0xcac4b8)
    ridge(939,2,0x52738f,0x9db0b7)
    ridge(967,3,0x203f5c,0x668699)
    ctx.saveGState();ctx.clip(to:.init(x:0,y:958,width:1080,height:482))
    wash([0x8faab5,0x5c869e,0x335b75,0x163955],[0,0.13,0.56,1],.init(x:0,y:958),.init(x:0,y:1440))
    for _ in 0..<12600 {
        let d=random(),x=random()*1110-30
        let light=abs(x-811)<random()*(60+235*d)
        let c=light ? 0xffe8b4:random()>0.54 ? 0xb9d7e9:0x182f4d
        ctx.setFillColor(col(c,random()*(light ? 0.74:0.22)*(1-0.78*d)))
        ctx.fillEllipse(in:.init(x:x,y:958+482*d,width:2+random()*(12+60*d),height:0.7+random()*(0.7+1.8*d)))
    }
    ctx.restoreGState()
    if CommandLine.arguments.contains("--cover"){return}
    place(249,1160,0.78){
        pen([(-34,0),(40,-3),(27,6),(-24,7)],0x1f3d57,1,0x1f3d57)
        pen([(2,-7),(2,-98)],0x284566,1.2)
        pen([(6,-10),(6,-91),(33,-10)],0xfff6d9,1,0xfff6d9)
        pen([(-2,-10),(-2,-73),(-26,-9)],0xfff5dc,1,0xfff5dc)
        for i in 0...36 {
            let j=D(i)
            ctx.setFillColor(col(i<6 ? 0x112c43:0xfff6dc,random()*0.39*(1-j/38)))
            ctx.fillEllipse(in:.init(x:random()*40-34,y:10+j*2.7,width:26*random()+4,height:1+random()*2.3))
        }
    }
}
func desktopBase(){
    if style=="native" {
        // Use the static rendition of macOS DefaultDesktop, framed for the vertical video.
        let photo=load("/System/Library/Wallpapers/.default/DefaultAerial.jpg")
        let w=D(H)*D(photo.width)/D(photo.height)
        state {
            ctx.translateBy(x:0,y:D(H));ctx.scaleBy(x:1,y:-1)
            ctx.draw(photo,in:CGRect(x:-(w-D(W))*0.65,y:0,width:w,height:D(H)))
        }
        return
    }
    randomState=1843
    switch style {
    case "linen":
        wash([0xfffbf1,0xefece5,0xdddeda],[0,0.55,1],.zero,.init(x:740,y:1440))
        atmosphere(1024,306,765,0xe4edf2,0.68)
        sweep([-10,1090,345,1112,826,654,1090,687],[0xf5f3ed,0xe5e6e3,0xcfd7d9],.init(x:802,y:646),.init(x:1048,y:1327))
        sweep([-10,1190,350,988,815,1110,1090,1013],[0xfefaf0,0xebebe9,0xd4dbdf],.init(x:210,y:1040),.init(x:850,y:1440))
    case "mist":
        wash([0x233958,0x5982a8,0x9abed7],[0,0.54,1],.zero,.init(x:790,y:1150))
        atmosphere(1040,567,679,0xdde2fa,0.54)
        sweep([-10,999,350,886,617,473,1090,506],[0xbfd3e6,0x789bbe,0x345772],.init(x:890,y:485),.init(x:1010,y:1214))
        sweep([-10,757,291,766,729,1098,1090,1110],[0x99c3d1,0x4f87a2,0x2e577b],.init(x:123,y:760),.init(x:31,y:1212))
        sweep([-10,1287,423,1100,786,1171,1090,873],[0x6ca1bc,0x305d85,0x143454],.init(x:989,y:901),.init(x:835,y:1432))
    default:bay()
    }
    let px=ctx.data!.assumingMemoryBound(to:UInt8.self)
    for i in 0..<(W*H){
        let grain=Int((random()+random()-1)*(daylight ? 6:9))
        for j in 1...3 {px[4*i+j]=UInt8(clamping:Int(px[4*i+j])+grain)}
    }
}
screen {desktopBase()}
imgs["desktop"]=ctx.makeImage()!
func symbol(_ s:String,_ x:D,_ y:D,_ w:D,_ c:Int=ink){
    if imgs["sf"+s]==nil,let sym=NSImage(systemSymbolName:s,accessibilityDescription:nil)?.withSymbolConfiguration(.init(pointSize:72,weight:.regular)){
        var f=CGRect(origin:.zero,size:sym.size)
        imgs["sf"+s]=sym.cgImage(forProposedRect:&f,context:nil,hints:nil)
    }
    guard let mask=imgs["sf"+s] else{return}
    let h=w*D(mask.height)/D(mask.width)
    state{
        ctx.translateBy(x:x,y:y);ctx.scaleBy(x:1,y:-1)
        let r=CGRect(x:-w/2,y:-h/2,width:w,height:h)
        ctx.clip(to:r,mask:mask);ctx.setFillColor(col(c));ctx.fill(r)
    }
}
func menu(_ app:String){
    box(0,0,1080,56,0,0xf7fbff,0.21)
    symbol("apple.logo",43,27,23,(daylight ? ink:white))
    text(app,83,27,26,(daylight ? ink:white),.bold,0)
    text("文件     编辑     显示     窗口",201,27,25,(daylight ? ink:white),.medium,0)
    symbol("wifi",715,28,34,(daylight ? ink:white));symbol("magnifyingglass",779,28,25,(daylight ? ink:white))
    symbol("switch.2",837,28,31,(daylight ? ink:white))
    text("周五  16:08",1033,27,26,(daylight ? ink:white),.medium,1)
}
func dock(_ t:D,_ app:String){
    let lift=ramp(t,7.66,7.92)*(1-ramp(t,7.96,8.26))
    state{shadow(0.28,22,9);box(93,1286,894,126,35,0xeef9ff,0.36)}
    ctx.setStrokeColor(col(white,0.55));ctx.setLineWidth(1.5)
    ctx.addPath(CGPath(roundedRect:.init(x:93,y:1286,width:894,height:126),cornerWidth:35,cornerHeight:35,transform:nil));ctx.strokePath()
    for (i,name) in dockNames.enumerated(){
        let x=169+D(i)*106, k=name=="chat" ? lift:0
        image(name,x,1343-28*k,104+26*k,0,0.32)
        if ["finder","safari","chat","memora"].contains(name){oval(x,1397,3.6,3.6,0x182232)}
    }
}
func glow(_ s:String,_ x:D,_ y:D,_ size:D,_ weight:NSFont.Weight = .semibold,_ c:Int=white){
    state{if !daylight {shadow(0.86,7,2)};text(s,x,y,size,daylight ? ink:c,weight)}
}
func head(_ s:String,_ y:D,_ size:D=90,_ color:Int=white){
    state{if !daylight {shadow(style=="native" ? 0.54:0.16,15,4)};text(s,68,y,size,daylight && color==white ? ink:color,.bold,0,-size*0.046)}
}
func stagedFolder(){
    image("folder",971,177,114,0,0.42)
    glow("旅行",971,249,25)
}
func clutter(_ t:D){
    for i in 0..<12 {
        let j=i%4, row=i/4
        let a=pop((t+0.57-D(i)*0.123)/0.56)
        if a<0.002{continue}
        let x=170+D(j)*246,y=522+D(row)*249
        let file="tn"+files[i],pic=imgs[file]!
        let ratio=D(pic.width)/D(pic.height)
        let w=min(159,117*ratio),h=w/ratio
        place(x,y,a){
            state{shadow(0.44,9,4);box(-w/2-5,-h/2-5,w+10,h+10,2,white)}
            image(file,0,0,w)
            glow("截屏 2026-12-18",0,96,25)
            glow(String(format:"%02d.%02d.%02d",9+i/3,(7+13*i)%60,(11+7*i)%60),0,129,25)
        }
    }
}
func lights(_ x:D,_ y:D,_ gap:D=37){
    for (i,c) in [0xff5f57,0xfebc2e,0x28c840].enumerated(){oval(x+D(i)*gap,y,11.5,11.5,c)}
}
func window(_ x:D,_ y:D,_ w:D,_ h:D,_ corner:D,_ c:Int,_ body:()->Void){
    place(x,y){
        state{shadow(0.39,45,20);box(0,0,w,h,corner,c)}
        state{clip(0,0,w,h,corner);body()}
        ctx.addPath(CGPath(roundedRect:CGRect(x:0,y:0,width:w,height:h),cornerWidth:corner,cornerHeight:corner,transform:nil))
        ctx.setLineWidth(1.5);ctx.setStrokeColor(col(white,0.56));ctx.strokePath()
    }
}
func first(_ t:D){
    head("以前发张图，",192,94)
    reveal(ramp(t,0.54,0.91)){head("桌面就多一张。",318,102,honey)}
    clutter(t)
    let m=ramp(t,0.4,1.19),q=ramp(t,1.29,2.13)
    pointer(875-346*m+195*q,874-276*m+206*q+60*sin(m*D.pi),0.85)
}
func start(_ t:D){
    head("现在用 Memora",188,88)
    head("点「开启记录」",309,97,honey)
    let p=ramp(t,2.69,3.69)
    image("first",540,760,976,0,1.18)
    let v=ramp(t,3.29,3.64)
    group(v){loop(882,546,169,75,-0.06,red,5)}
    mouse(mix(319,912,p),mix(971,555,p)-56*sin(p*D.pi),t,3.94)
}
func cross(_ x:D,_ y:D){
    state {
        shadow(0.58,5,1)
        for i in [-1.0,1.0]{
            pen([(x+4*i,y),(x+31*i,y)],ink,6)
            pen([(x,y+4*i),(x,y+31*i)],ink,6)
            pen([(x+4*i,y),(x+31*i,y)],white,2.2)
            pen([(x,y+4*i),(x,y+31*i)],white,2.2)
        }
    }
}
func web(_ t:D){
    let x=123.0,top=269.0,w=834.0,k=w/1020,h=880*k
    let y=top+74
    window(x,top,w,h+74,28,0xf4f4f6){
        lights(36,37,33)
        symbol("chevron.left",167,37,15,0x434850)
        symbol("chevron.right",213,37,15,0x95979a)
        box(259,13,370,49,14,white)
        text("周末出走",444,37,23,ink,.medium)
        symbol("arrow.clockwise",602,37,19,0x606468)
        symbol("square.and.arrow.up",711,37,26,0x474a4c)
        symbol("plus",773,37,26,0x474a4c)
        image("web",w/2,74+h/2,w)
    }
    let progress=ramp(t,5.55,6.63), arrive=ramp(t,5.04,5.53)
    let l=x+30*k,u=y+112*k,dx=960*k*progress,dy=650*k*(progress+0.085*sin(progress*D.pi))
    let active=ramp(t,4.97,5.18)*(1-ramp(t,6.73,6.82))
    group(active){
        ctx.beginPath();ctx.addRect(.init(x:x,y:top,width:w,height:h+74))
        ctx.addRect(.init(x:l,y:u,width:dx,height:dy))
        ctx.setFillColor(col(0x071026,0.36));ctx.drawPath(using:.eoFill)
        if progress>0 {pen([(l,u),(l+dx,u),(l+dx,u+dy),(l,u+dy),(l,u)],white,3)}
        let a=l+dx+(1-arrive)*300,b=u+dy+(1-arrive)*281
        cross(a,b)
        if progress>0.048 {
            state {shadow(0.26,5,3);box(a-156,b+19,151,43,12,ink,0.82)}
            text("\(Int(dx/k+0.5)) × \(Int(dy/k+0.5))",a-81,b+40,23,white,.medium)
        }
    }
    let flash=ramp(t,6.68,6.76)*(1-ramp(t,6.76,7.03))
    box(l,u,960*k,650*k,0,white,0.79*flash)
    let success=ramp(t,6.84,7.09)
    group(1-success){head("框一下要发的图",162,84)}
    reveal(success){
        place(540,160){box(-274,-50,548,100,50,white,0.97);symbol("checkmark.circle.fill",-225,0,44,0x31ae55);text(toast,23,1,36,ink,.medium)}
    }
    keys(["option","command","A"],t,[5.01],1151,0.88)
    let z=ramp(t,7.19,7.94)
    group(ramp(t,7.1,7.32)){pointer(892-504*z,902+435*z-49*sin(z*D.pi),0.83)}
}
func avatar(_ name:String,_ x:D,_ y:D,_ size:D){
    state{clip(x-size/2,y-size/2,size,size,9)
        image(name,x,y,size*1.73)}
}
// This local chat layout has no connection to an account or messaging service.
func chat(_ t:D){
    let enter=ramp(t,7.96,8.34)
    let leave=ramp(t,10.94,11.47)
    let p=ramp(t,8.76,8.94),send=ramp(t,9.8,10.17)
    let zoom=0.53+0.47*enter-0.93*leave
    group(1-ramp(t,10.89,11.22)){
        let msg=ramp(t,9.30,9.53)
        group(1-msg){head("切到微信，粘贴",163,84)}
        reveal(msg){head("按回车发出去",163,84)}
        keys(t<9.39 ? ["command","V"]:["return"],t,[8.76,9.83],1141,0.91)
        glow("微信界面示意",540,1243,25,.medium)
    }
    place(mix(390,540,enter)-150*leave,668+(1-enter)*548+655*leave,zoom){
        window(-473,-381,946,762,27,0xf3f3f3){
            box(0,0,116,762,0,0xe3e6e8)
            lights(30,33,28)
            avatar("fuji",58,117,66)
            for (i,s) in ["message.fill","person.2","cube","bookmark","folder","circle.circle"].enumerated(){
                symbol(s,58,226+77*D(i),41,i==0 ? 0x10b866:0x616669)
            }
            symbol("line.3.horizontal",58,704,35,0x616669)
            text("小林",154,50,36,ink,.medium,0)
            symbol("phone",798,51,34);symbol("video",852,51,40);symbol("ellipsis",908,50,34)
            box(116,98,830,1.6,0,0xdcdcdc)
            text("16:08",534,133,25,0x999999,.regular)
            let shift=20*send
            avatar("photo",187,220-shift*0.25,70)
            box(248,183-shift*0.25,308,78,12,white)
            pen([(252,203-shift*0.25),(237,218-shift*0.25),(252,233-shift*0.25)],white,1,white)
            text("路线发我一下呗",402,222-shift*0.25,35,ink,.regular)
            let border=492-64*p+130*send
            box(116,border,830,762-border,0,0xfafafa)
            box(116,border,830,1.5,0,0xd8d8d8)
            for (i,key) in ["face.smiling","folder","scissors","bubble.left.and.bubble.right"].enumerated(){
                symbol(key,169+71*D(i),border+42,35,0x3f4245)
            }
            symbol("mic",895,border+42,25,0x3f4245)
            if t<8.76 || t>10.15 {box(155,border+99,3,41,0,0x1da958)}
            if p>0 {
                let w=316+76*send
                let x=311+295*send,y=616-196*send
                group(p){
                    place(x,y,0.82+0.18*p){
                        state{clip(-w/2,-w*650/1920,w,w*650/960,13);image("pasted",0,0,w)}
                    }
                }
                if send<0.05 {box(480,681,3,39,0,0x1da958)}
            }
            group(send){avatar("fuji",872,323,71)}
        }
    }
    let q=ramp(t,10.08,10.85)
    group(ramp(t,10.12,10.41)*(1-ramp(t,10.96,11.21))){
        mouse(607-512*q,735-412*q-130*sin(q*D.pi),t,10.92)
    }
}
func clean(_ t:D){
    let a=ramp(t,11.42,11.66)
    reveal(a){head("图发出去了。",195,95)}
    reveal(ramp(t,11.91,12.21)){head("桌面没多一张。",324,100,honey)}
    let q=ramp(t,11.0,12.91)
    pointer(96+634*q,323+531*q+42*sin(q*D.pi),0.87)
}
func finish(_ t:D){
    let a=ramp(t,13.7,14.14)
    head("还想用刚才那张？",185,87)
    reveal(a){head("它在 Memora 里。",305,93,honey)}
    let rise=pop((t-13.69)/0.92)
    if rise>0{
        group(ramp(t,13.69,13.94)){
            image("history",540,725+415*(1-rise),973,0,1.35)
        }
    }
    let m=ramp(t,14.16,15.09)
    group(ramp(t,14.07,14.39)){
        pointer(847-521*m,915-146*m-79*sin(m*D.pi),0.96)
    }
    keys(["shift","command","V"],t,[13.67],1152,0.92)
}
func desktop(_ t:D){
    image("desktop",540,720,1080)
    let app=t<4.35 ? "访达":t<7.97 ? "Safari":t<11.18 ? "微信":"访达"
    menu(app)
    dock(t,app)
    if t>2.53 {group(ramp(t,2.53,2.83)){stagedFolder()}}
}
func film(_ t:D){
    randomState=774
    screen{
        desktop(t)
        let cuts=[-1.0,2.57,4.35,7.99,11.47,13.02,18.0]
        for i in 0...5 {
            let a=ramp(t,cuts[i]-0.06,cuts[i]+0.23)
            let b=ramp(t,cuts[i+1]-0.17,cuts[i+1]+0.065)
            if i==3 {
                if t>=7.95 && t<11.49 {group(a*(1-b)){chat(t)}}
            }else if i==4 {
                if t>=10.98 && t<13.24 {group(1-b){clean(t)}}
            }else{
                group(a*(1-b)){
                    place(0,46*(1-a)-44*b){
                        switch i{case 0:first(t);case 1:start(t);case 2:web(t);default:finish(t)}
                    }
                }
            }
        }
    }
}
func cover(){
    screen {
        image("desktop",540,720,1080)
        menu("访达")
        head("Mac 截图发微信",225,127)
        head("不用存桌面",411,166,honey)
        rule(81,523,766,1,honey)
        place(508,849,1,-0.068){
            state{shadow(0.38,39,18);box(-404,-270,808,540,13,white)}
            state {clip(-399,-266,798,532,11);image("region",0,0,798)}
            for i in [-1.0,1.0]{for j in [-1.0,1.0]{
                let x=426*i,y=291*j
                pen([(x-47*i,y),(x,y),(x,y-47*j)],daylight ? honey:white,7)
            }}
            cross(-424,-289)
        }
        place(881,1032,1,0.11){
            image("chat",0,0,272,0,1.06)
        }
        pointer(933,1104,1.35)
        dock(-2,"访达")
    }
}
if CommandLine.arguments.contains("--cover"){
    cover();png(ctx.makeImage()!,dest+"封面.png")
} else if CommandLine.arguments.contains("--looks"){
    try! FileManager.default.createDirectory(atPath:out+"wallpaper",withIntermediateDirectories:true)
    for (i,t) in [1.6,9.17,12.68,16.2].enumerated(){film(t);png(ctx.makeImage()!,out+"wallpaper/"+style+"-\(i).png")}
    cover();png(ctx.makeImage()!,out+"wallpaper/"+style+"-4.png")
} else if CommandLine.arguments.contains("--check"){
    cover();png(ctx.makeImage()!,dest+"封面.png")
    guideCover();png(ctx.makeImage()!,dest+"封面-快捷键版.png")
    for (i,t) in [1.6,3.8,5.08,6.27,7.13,8.42,9.16,10.38,11.12,12.65,14.25,16.58].enumerated(){
        film(t);png(ctx.makeImage()!,out+"frame\(i).png")
    }
} else {
    for i in 0..<(fps*total){autoreleasepool{
        film(D(i)/D(fps))
        FileHandle.standardOutput.write(Data(bytesNoCopy:ctx.data!,count:W*H*4,deallocator:.none))
    }}
}

func guideCover(){
    screen{
        box(0,0,1080,1440,0,0xfffcf2)
        var g:UInt64=385
        let px=ctx.data!.assumingMemoryBound(to:UInt8.self)
        for i in 0..<(W*H) {
            g = g &* 6364136223846793005 &+ 1
            let delta=Int(g>>61)-4
            for j in 1...3 {px[4*i+j]=UInt8(clamping:Int(px[4*i+j])+delta)}
        }
        let navy=0x0b1933, cobalt=0x1553d5
        text("Mac 截图发微信",66,167,133,navy,.heavy,0,-5.5)
        text("不用存桌面",65,343,170,cobalt,.black,0,-6)
        rule(76,460,680,1,cobalt)
        place(507,806,1,-0.064){
            state{shadow(0.22,34,17);box(-404,-276,808,552,5,white)}
            image("region",0,0,795)
            for i in [-1.0,1.0]{for j in [-1.0,1.0]{
                let x=428*i,y=298*j
                pen([(x-i*46,y),(x,y),(x,y-46*j)],cobalt,7)
            }}
            cross(-426,-298)
        }
        place(882,969,1,0.145){image("chat",0,0,278,0,0.92)}
        pointer(934,1030,1.13)
        place(-248,0){keys(["option","command","A"],3,[],1254,0.83)}
        arrow([569,1254,599,1241,632,1241,669,1256],cobalt)
        place(300,0){keys(["command","V"],3,[],1254,0.83)}
        text("用 Memora 框选",291,1361,38,navy,.semibold)
        text("粘贴到微信",840,1361,38,navy,.semibold)
    }
}
