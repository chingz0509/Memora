import AppKit
import CoreText

// Coordinates are screen points with origin at the top left.
let W=1080, H=1440, fps=30
let cs=CGColorSpace(name: CGColorSpace.sRGB)!
let ctx=CGContext(data:nil,width:W,height:H,bitsPerComponent:8,bytesPerRow:4*W,space:cs,
                  bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
typealias D = Double
let out="build/screen-search/"
let ink=0x0c1737, blue=0x1856ea, muted=0x4a5872, white=0xffffff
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
imgs["brand"]=load("docs/assets/wordmark.png")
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
let orange=0xff7043, gold=0xffbc37, paper=0xfffdf5
func star(_ x:D,_ y:D,_ size:D,_ a:D,_ c:Int=gold) {
    place(x,y,size,a) {pen([(0,-27),(6,-7),(23,0),(6,6),(0,27),(-6,6),(-23,0),(-6,-7)],ink,3,c)}
}
let dest="Launch/小红书-第四篇/"
let lemon=0xffdf74, mint=0x99f0d7, ice=0xc2d6ff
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
func gradient(_ colors:[Int],_ h:D){
    let g=CGGradient(colorsSpace:cs,colors:colors.map{col($0)} as CFArray,locations:nil)!
    ctx.drawLinearGradient(g,start:.zero,end:CGPoint(x:0,y:h),options:[.drawsAfterEndLocation])
}
func spark(_ x:D,_ y:D,_ size:D,_ color:Int=lemon){
    place(x,y,size) {
        curve([0,-24, 2,-7,6,-4,21,0, 5,2,4,6,0,24, -3,6,-5,4,-21,0, -4,-3,-3,-6,0,-24],color,1,color)
    }
}
func kitty(_ c:Int) {
    curve([-57,1, -43,-63,-56,-107,-20,-141, -55,-156,-58,-186,-51,-228, -45,-232,-24,-213,-18,-210, -6,-214,7,-215,21,-210, 29,-213,38,-225,54,-228, 55,-199,64,-163,32,-144, 52,-121,71,-41,60,0],c,3,c)
    curve([12,-14,82,37,166,-71,130,-72, 97,-73,106,10,21,3],c,14,c)
}
func rooftop() {
    gradient([0x1441a9,0x3269d7,0xa19ad7,0xff996c],744)
    for j in 1...47 {
        let x=D((j*157)%1050+15),y=D((j*j*18+29*j)%475+12)
        if (x>700 || y>355 || y<55) && !(x>772 && y<320) {oval(x,y,2,2,paper)}
    }
    for (x,y,s) in [(742.0,302.0,0.7),(666,58,0.67),(621,388,0.59),(201,420,0.8),(1025,356,0.8),(427,47,0.39)]{spark(x,y,s)}
    oval(884,179,117,117,0xffeaab)
    oval(845,151,21,21,0xffdf96);oval(909,226,32,32,0xffdf96);oval(914,178,11,11,0xffdf96)
    text("天台放映会",68,152,122,paper,.heavy,0,-2)
    text("周六 19:30 开场",75,285,69,lemon,.bold,0)
    text("白塔书店 6 楼",76,369,48,paper,.semibold,0)
    for k in 0...1{
        for i in 0..<19 {
            let x=D(i)*65-39, y=D(456+(i*93+67*k)%134+57*k)
            let c=k==0 ? 0x48589c:0x263e85
            box(x,y,69,348,0,c)
            if i%3==0 {pen([(x+19,y),(x+19,y-51)],c,4)}
            if i%2==0 {box(x+25,y-17,28,24,0,c)}
            for j in 0..<10 where (i*i+j*13+k)%5<2 {
                box(x+13+25*D(j%2),y+17+26*D(j/2),9,13,1,j%3==0 ? lemon:0xffac86,0.86)
            }
        }
    }
    place(772,648,1.28){kitty(ink)}
    place(933,648,0.9){ctx.scaleBy(x:-1,y:1);kitty(ink)}
    box(0,641,1080,105,0,ink)
    for j in 0..<22{box(17+49*D(j),688,24,19,3,0xe4ebff)}
    curve([-15,447,169,626,458,530,554,432],ink,4)
    for i in 0...10 {
        let x=D(i)*0.09+0.04, a=1-x
        let u = -15*a*a*a+3*169*a*a*x+3*458*a*x*x+554*x*x*x
        let v=447*a*a*a+3*626*a*a*x+3*530*a*x*x+432*x*x*x
        pen([(u,v),(u,v+12)],ink,5);oval(u,v+18,7,9,lemon)
    }
}
func other(_ flowers:Bool){
    let bg=flowers ? 0xffac88:0x9ce3c4, fg=flowers ? 0x972234:0x094f42
    box(0,0,1080,744,0,bg)
    text(flowers ? "周末花市":"森林音乐会",67,147,124,fg,.heavy,0)
    text(flowers ? "周日 10:00 开市":"周五 18:00 开演",74,277,65,fg,.bold,0)
    if flowers {
        for j in 0..<6{
            place(D(j*206+35),D(472+(j*119)%214),j==4 ? 1.25:0.93,0.38*D(j)){
                for i in 0..<8 {place(0,0,1,tau*D(i)/8){oval(0,-101,49,85,j%2==0 ? 0xff4c31:paper)}}
                oval(0,0,62,62,0xffd437)
            }
        }
    } else {
        oval(861,189,126,126,0xffef93)
        for layer in 0...1 {
            for i in 0...13 {
                let x=D(i*95-30), y=D(336+(i*i*53+layer*44)%159+layer*110)
                let c=layer==0 ? 0x228d77:fg
                pen([(x-116,745),(x,y),(x+116,745)],c,2,c)
            }
        }
        text("♫",554,387,129,fg)
        text("♪",302,397,84,fg)
    }
}
if CommandLine.arguments.contains("--art"){
    for name in ["blue","red","green"] {
        screen {if name=="blue"{rooftop()}else{other(name=="red")}}
        let img=ctx.makeImage()!.cropping(to:CGRect(x:0,y:0,width:1080,height:744))!
        png(img,out+name+".png")
    }
    exit(0)
}
func cursor(_ x:D,_ y:D,_ push:D=0,_ beam:Bool=false){
    place(x,y,1-push*0.17) {
        shadow(0.23,7,4)
        if beam {
            for (c,w) in [(white,10.0),(ink,5.0)]{
                pen([(0,-24),(0,24)],c,w);pen([(-8,-24),(8,-24)],c,w);pen([(-8,24),(8,24)],c,w)
            }
        } else {
            pen([(0,0),(2,63),(18,48),(31,74),(44,68),(31,42),(53,41)],white,5,0x151927)
        }
    }
}
for n in ["green","red","blue","all","found","preview"]{imgs[n]=load(out+n+".png")}
imgs["brand"]=load("docs/assets/wordmark-dark.png")
func night()->CGImage {
    screen {
        gradient([0x0c183e,0x1a3278,0x405cb0,0x7764af],1440)
        for i in 1...105 {
            let r=D((i*49)%13)/8+0.62
            oval(D((i*2971)%1080),D((i*i*137+36*i)%1440),r,r,0x8ca8e8)
        }
        for i in 0...3{
            let c=[0x4659a2,0x293c82,0x182c63,0x0f1e46][i]
            for j in 0...19{
                let x=D(j*62-65+i*23), y=D(1203+i*59+((157*j+61*i)%101))
                box(x,y,68,300,0,c)
                if j%4==1{box(x+8,y-16,28,19,0,c);pen([(x+27,y),(x+27,y-35)],c,3)}
                for k in 0..<12 where (j*j+k*19+i)%8<3{
                    box(x+11+20*D(k%3),y+13+23*D(k/3),7,10,1,(i+j+k)%2==0 ? 0xffd38c:ice,0.74)
                }
            }
        }
    }
    var seed:UInt64 = 55
    let pixels=ctx.data!.assumingMemoryBound(to:UInt8.self)
    for k in 0..<(W*H){
        seed=seed &* 6364136223846793005 &+ 1
        let f=Int(seed>>61)-4
        for j in 1...3 { pixels[k*4+j]=UInt8(clamping:Int(pixels[k*4+j])+f) }
    }
    return ctx.makeImage()!
}
imgs["night"]=night()
func surroundings(_ t:D) {
    let zoom=ramp(t,1.94,2.54)
    image("night",540,720+60*zoom,1080+96*zoom)
    for (j,p) in [(87.0,185.0),(965,406),(99,1115),(1004,1003),(337,62),(899,168),(54,682),(994,629)].enumerated(){
        spark(p.0,p.1,(0.44+0.12*sin(t*2.4+D(j)))*(j%2==0 ? 1:1.65),j%3==1 ? lemon:ice)
    }
}
func border(_ x:D,_ y:D,_ w:D,_ h:D,_ r:D,_ c:Int,_ weight:D) {
    ctx.addPath(CGPath(roundedRect:.init(x:x,y:y,width:w,height:h),cornerWidth:r,cornerHeight:r,transform:nil))
    ctx.setLineWidth(weight);ctx.setStrokeColor(col(c));ctx.strokePath()
}
func poster(_ name:String,_ x:D,_ y:D,_ w:D,_ angle:D){
    let h=w*744/1080
    place(x,y,1,angle){
        state {shadow(0.48,40,25);box(-w/2-11,-h/2-11,w+22,h+22,27,0xfffdf5)}
        state{
            ctx.addPath(CGPath(roundedRect:CGRect(x:-w/2,y:-h/2,width:w,height:h),cornerWidth:16,cornerHeight:16,transform:nil));ctx.clip()
            image(name,0,0,w)
        }
    }
}
func search(_ fraction:D){
    let x = -296.0
    state {shadow(0.23,22,13);box(-315,-61,630,122,61,white)}
    border(x+35,-24,42,42,21,blue,7)
    pen([(x+73,13),(x+89,30)],blue,7)
    text("天台",x+121,-2,58,ink,.bold,0)
    box(x+247,-34,4,67,2,blue,fraction)
    oval(248,0,24,24,0xe4ebfa)
    pen([(241,-7),(255,7)],muted,4);pen([(255,-7),(241,7)],muted,4)
}
func open(_ t:D) {
    image("brand",540,117,250)
    text("Mac 截图太多？",552,283,96,paper,.heavy,0.5,-2.5)
    text("试试搜图里的字",540,416,111,lemon,.heavy,0.5,-3)
    let sw=sin(t*2.9)
    poster("green",383-8*sw,915+6*sw,588,-0.26-0.05*sw)
    poster("red",700+8*sw,914-6*sw,580,0.25+0.02*sw)
    poster("blue",540,972-13*sw,744,-0.055+0.026*sw)
    place(540,585+sw*5,1+0.014*sw){search(0.5+0.5*cos(7*t))}
    spark(918,576,1.12);spark(170,557,0.8,white)
    if t>0 {
        let p=ramp(t,0.27,0.77)
        group(p){place(540,972-13*sw,1,-0.055+0.026*sw){
            state{ctx.clip(to:CGRect(x:-345,y:-213,width:203*p,height:119));curve([-333,-92,-294,-97,-253,-94,-177,-103],lemon,7)}
        }}
    }
}
func title(_ i:Int,_ a:String,_ b:String){
    image("brand",198,101,226)
    text("0" + String(i)+"  /  03",990,105,33,ice,.medium,1,1)
    text(a,540,255,83,lemon,.heavy,0.5,-2.3)
    text(b,540,369,43,paper,.semibold,0.5,-0.5)
}
func caps(_ words:[String],_ t:D,_ at:D,_ label:String){
    let stride=110.0, length=D(words.count)*stride-14
    let labelW=D(label.count)*46
    let left=540-(length+34+labelW)*0.5
    for (i,s) in words.enumerated(){
        let d=t-at-D(i)*0.04
        let f=ramp(d,0,0.1)*(1-ramp(d,0.18,0.42))
        place(left+stride*D(i)+48,1173+6*f){
            state{shadow(0.23,18,7);box(-48,-43,96,93-6*f,21,0xbbc9ec)}
            box(-48,-44,96,86,20,paper);box(-48,-44,96,86,20,lemon,f)
            text(s,0,-2,47,ink,.semibold)
        }
    }
    text(label,left+length+34,1174,46,white,.bold,0)
}
func capture(_ t:D,_ still:Bool){
    title(1,"先把海报截下来","打开 Memora，点「开启记录」")
    let f=still ? 1:ramp(t,3.39,4.45)
    let y=775.0
    poster("blue",540,y,808,0)
    let w=862.0,h=610.0
    let x=109.0,b=y-h/2,u=w*f,v=h*f
    group(still ? 1:ramp(t,3.08,3.38)){
        state {
            ctx.setLineDash(phase:0,lengths:[12,9])
            border(x,b,u,v,1,white,3)
        }
        for (ax,ay) in [(x,b),(x+u,b),(x,b+v),(x+u,b+v)]{
            box(ax-8,ay-8,16,16,3,white)
        }
        place(x+u,b+v){
            for (c,r) in [(ink,10.0),(white,5.0)]{
                pen([(-30,0),(30,0)],c,r);pen([(0,-30),(0,30)],c,r)
            }
        }
    }
    caps(["⌥","⌘","A"],t,2.98,"框选截图")
    if still {text("首次使用需允许屏幕录制",540,1302,32,paper,.medium)}
}
func findShot(_ t:D,_ still:Bool){
    title(2,"只记得「天台」？","搜这两个字，就找到了海报")
    let p=still ? 1:ramp(t,7.73,8.08)
    let appear=still ? 1:pop((t-6.44)/0.91)
    if p<1 {
        group((1-ramp(t,7.65,7.93))*ramp(t,6.43,6.75)){
            image("all",540,774+192*(1-appear),982*appear,0,1)
            group(ramp(t,6.95,7.27)){cursor(475-258*ramp(t,6.93,7.47),795-192*ramp(t,6.93,7.47),0,true)}
        }
        group(1-ramp(t,6.26,6.61)){
            text("电影几点开场来着？",540,752,58,white,.bold)
        }
    }
    group(p){
        image("found",540,769+36*(1-p),834,0,1)
        if !still {box(236,505,3,41,1,blue,0.5+0.5*cos(t*8))}
    }
    caps(["⇧","⌘","V"],t,6.25,"打开剪贴板")
    if still{text("只搜 Memora 已收录并识别的截图",540,1302,31,paper,.medium)}
}
func detail(_ t:D,_ still:Bool){
    title(3,"周六 19:30，找到了！","按 ⌘Y 预览，点「复制文字」")
    let p=still ? 1:pop((t-10.29)/0.82)
    group(still ? 0:1-ramp(t,10.24,10.5)){image("found",540,769,834,0,1)}
    let x=540.0,y=775.0
    group(still ? 1:ramp(t,10.31,10.6)){
        place(x,y,0.92+0.08*p){
            state{shadow(0.28,39,17);box(-337,-327,674,654,25,white)}
            state {
                ctx.addPath(CGPath(roundedRect:CGRect(x:-337,y:-327,width:674,height:654),cornerWidth:25,cornerHeight:25,transform:nil));ctx.clip()
                image("preview",0,0,674)
            }
            let b=still ? 1:ramp(t,10.72,11.23)
            group(b){border(203,85,116,46,12,blue,4)}
            if !still{
                let q=ramp(t,11.36,12.22), tap = sin(.pi*ramp(t,12.17,12.43))
                group(ramp(t,11.1,11.46)*(1-ramp(t,12.67,13.03))){
                    cursor(-52+330*q,247-129*q-28*sin(.pi*q),tap)
                    let k=ramp(t,12.28,12.82)
                    group(1-k){let r=8+k*57; border(278-r,118-r,2*r,2*r,r,blue,4*k)}
                }
            }
        }
    }
    let q=still ? 1:ramp(t,12.46,12.82)
    group(1-q){caps(["⌘","Y"],t,10.16,"预览截图")}
    group(q){
        text("时间和地址都不用手打了",540,1188+20*(1-q),49,white,.bold)
        text("发给朋友前，记得核对一下",540,1300,34,paper,.medium)
    }
}
func page(_ n:Int,_ t:D,_ still:Bool){
    switch n {case 0:open(t);case 1:capture(t,still);case 2:findShot(t,still);default:detail(t,still)}
}
func film(_ t:D,_ slide:Int?=nil){
    screen{
        surroundings(t)
        if let slide {page(slide,t,true);return}
        let cuts=[-1.0,2.2,5.59,9.74,16.0]
        for j in 0...3 {
            let a=ramp(t,cuts[j]-0.15,cuts[j]+0.24),b=ramp(t,cuts[j+1]-0.18,cuts[j+1]+0.14)
            group(a*(1-b)){
                place(0,119*(1-a)-144*b){page(j,t,false)}
            }
        }
        group(ramp(t,3.78,4.13)*(1-ramp(t,5.31,5.55))){
            text("首次使用需允许屏幕录制",540,1302,32,paper,.medium)
        }
        group(ramp(t,8.03,8.34)*(1-ramp(t,9.54,9.78))){
            text("只搜 Memora 已收录并识别的截图",540,1302,32,paper,.medium)
        }
    }
}
if CommandLine.arguments.contains("--slides"){
    for (j,name) in ["封面","框选截图","搜索天台","复制文字"].enumerated(){
        film([0,5,8.45,14][j],j)
        let art=ctx.makeImage()!
        png(art,out+"card\(j).png")
        png(art,dest+"图文/0\(j+1)-"+name+".png")
    }
} else {
    for i in 0..<(fps*15) {autoreleasepool {
        film(D(i)/D(fps))
        FileHandle.standardOutput.write(Data(bytesNoCopy:ctx.data!,count:W*H*4,deallocator:.none))
    }}
}
