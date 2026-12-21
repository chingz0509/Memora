import AppKit
import CoreText

// Coordinates are screen points with origin at the top left.
let W=1080, H=1440, fps=30
let cs=CGColorSpace(name: CGColorSpace.sRGB)!
let ctx=CGContext(data:nil,width:W,height:H,bitsPerComponent:8,bytesPerRow:4*W,space:cs,
                  bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
typealias D = Double
let out="build/clean-desk/"
let ink=0x1c1c20, blue=0x146ce3, muted=0x595745, white=0xffffff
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
let result=(try! String(contentsOfFile:out+"result.txt",encoding:.utf8)).components(separatedBy:"\n")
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
        state {shadow(0.21,16,9);box(-w/2,-h/2+11,w,h,24,0xaaa591)}
        box(-w/2,-h/2+9,w,h,24,on ? 0x102b84:0xcac7bb)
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
let dest="Launch/小红书-第四篇/截图不堆桌面/"
let total=20
let toast=try! String(contentsOfFile:out+"toast.txt",encoding:.utf8)
let honey=0xffd08b, milk=0xfff9ed
for n in ["captured","before","ready","history","search0","search1","compact","preview"] {imgs[n]=load(out+n+".png")}
imgs["poster"]=load("build/rooftop/poster.png")
imgs["coast"]=load("Resources/Enoden.png")
imgs["peak"]=load("Resources/Fuji.png")
imgs["cat"]=load("Tools/Promo/CatNotes/Inputs/note.png")
imgs["cinema"]=load("Tools/Promo/Rooftop/Cinema.png")
imgs["clips"]=load("docs/assets/select-compact.jpg")
imgs["guide"]=load("docs/assets/history-dark.png")
imgs["app"]=load("docs/assets/panel.jpg")
func gradient(_ start:D,_ end:D,_ colors:[Int],_ stops:[CGFloat]){
    let g=CGGradient(colorsSpace:cs,colors:colors.map{col($0)} as CFArray,locations:stops)!
    ctx.drawLinearGradient(g,start:.init(x:0,y:start),end:.init(x:0,y:end),options:[.drawsAfterEndLocation])
}
func dusk(){
    gradient(0,1030,[0x0a2139,0x204d65,0x588897,0xe29b76,0xffaf6e],[0,0.44,0.71,0.935,1])
    for _ in 0..<117 {
        let x=random()*1080, y=random()*635
        ctx.setFillColor(col(milk,random()*0.65))
        ctx.fillEllipse(in:.init(x:x,y:y,width:1.4+random()*2,height:1.7))
    }
    let sunX=840.0
    oval(sunX,998,54,54,0xffe3a0)
    for j in 0...1 {
        var land:[(D,D)]=[(0,1030)]
        var wave:D=0
        for i in 0...180 {
            let x=D(i)*6
            wave=wave*0.88+(random()-0.5)*9
            let y=1017+14*D(j)-pow((x-821)/900,2)*94 + 10*cos(x*0.021+D(j))+wave
            land.append((x,y))
        }
        land += [(1080,1050),(0,1050)]
        pen(land,j==0 ? 0x91605b:0x424759,0.5,j==0 ? 0x91605b:0x424759)
    }
    gradient(1034,1440,[0x4e6977,0x15364a,0x07192c],[0,0.31,1])
    for _ in 0..<6000 {
        let v=random(),y=1034+406*v, x=random()*1080
        let light=abs(x-sunX)<(21+v*195)*random()
        let r=random()
        ctx.setFillColor(col(light ? honey:r>0.54 ? 0x84abb6:0x021a30,(light ? 0.78:0.37)*random()*(1-0.88*v)))
        ctx.fill(CGRect(x:x,y:y,width:random()*(16+60*v),height:0.65+random()*(1.3+2.8*v)))
    }
    for i in 0...94 {
        let x=D(i)*5, height=pow((540-x)/540,2)*(random()*112+14)
        box(x,1034-height,7,height,0,0x2c3849)
        if height>9 && random()>0.49 {box(x,1039-height,2,3,0,honey)}
    }
    let px=ctx.data!.assumingMemoryBound(to:UInt8.self)
    for i in 0..<(W*H) {
        let delta=Int((random()+random()-1)*10)
        for j in 1...3 {px[4*i+j]=UInt8(clamping:Int(px[4*i+j])+delta)}
    }
}
screen{dusk()}
let landscape=ctx.makeImage()!
func back(_ t:D){
    state{ctx.translateBy(x:0,y:1440);ctx.scaleBy(x:1,y:-1);ctx.draw(landscape,in:CGRect(x:0,y:0,width:W,height:H))}
    for j in 0...38 {
        let x=846+sin(D(j)*127.2)*D(28+j), y=1039+3.8*D(j)
        let q=sin(t*2.94+D(j)*1.734)
        box(x+7*q,y,15+10*q,2,1,honey,max(0,0.34*q))
    }
}
func brand(){
    image("icon",104,103,74)
    text("Memora",153,104,39,milk,.bold,0,-0.8)
}
func title(_ s:String,_ y:D=234,_ size:D=86,_ c:Int=milk){
    text(s,72,y,size,c,.bold,0,-size*0.042)
}
func small(_ s:String,_ y:D=1308,_ size:D=37){
    state{shadow(0.45,12,4);text(s,540,y,size,milk,.medium,0.5,-0.5)}
}
func bubble(_ s:String,_ y:D,_ w:D,_ reply:Bool,_ a:D){
    let x=reply ? 987-w:90
    let c=reply ? 0x1479f6:0xf8f9fc
    if a<=0 {return}
    group(a){
        place(reply ? x+w:x,y+36,0.84+0.16*a){
            place(reply ? -w:0,-36){
                state{
                    if reply {ctx.translateBy(x:w,y:0);ctx.scaleBy(x:-1,y:1)}
                    curve([13,12,14,37,9,48,-9,55,16,59,31,53,46,42],c,1,c)
                }
                box(0,-57,w,114,53,c)
                text(s,w/2,0,51,reply ? white:ink,.medium,0.5,-1.2)
            }
        }
    }
}
let clips=["cat","peak","clips","poster","cinema","guide","app","coast","history","before","cat","peak"]
for key in Set(clips){
    let base=imgs[key]!, w=260, h=base.height*260/base.width
    let c=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:0,space:cs,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high
    c.draw(base,in:.init(x:0,y:0,width:w,height:h))
    imgs["thumb"+key]=c.makeImage()!
}
func files(_ t:D){
    for i in 0..<12 {
        let row=i/4, col=i%4
        let dt=t-0.27-0.085*D(i)
        if dt<0 {continue}
        let p=pop(dt/0.51)
        let x=171+D(col)*246,y=525+D(row)*211
        let name="thumb"+clips[i]
        let aspect=D(imgs[name]!.width)/D(imgs[name]!.height)
        let w=min(155.0,104*aspect),h=w/aspect
        place(x,y,p){
            state{shadow(0.34,9,4);box(-w/2-5,-h/2-5,w+10,h+10,3,white)}
            image(name,0,0,w)
            state{shadow(0.92,5,2)
                text("截屏 2026-12-18",0,86,24,white,.semibold,0.5,-0.2)
                text(String(format:"%02d.%02d.%02d",10+i/4,(i*7+2)%60,(i*17+46)%60),0,116,25,white,.medium)
            }
        }
    }
}
func intro(_ t:D){
    bubble("周六那场电影几点来着？",155,628,false,1)
    bubble("等下，我截了图！",322,475,true,pop((t-0.53)/0.66))
    files(t)
    let p=ramp(t,1.42,1.73)
    reveal(p){text("……哪张来着？",540,1240,83,honey,.bold,0.5,-2)}
    let m=ramp(t,1.0,1.68),a=ramp(t,1.77,2.45)
    group(ramp(t,0.83,1.1)){
        pointer(960-620*m+307*a,1117-535*m+237*a+80*sin(m*D.pi),1.04)
    }
}
func target(_ x:D,_ y:D){
    state {shadow(0.95,5,1)
        for s in [1.0,-1.0]{
            pen([(x+4*s,y),(x+32*s,y)],white,3.5)
            pen([(x,y+4*s),(x,y+32*s)],white,3.5)
        }
    }
}
func grab(_ t:D){
    title("用这个快捷键截图",217,87)
    let w=664.0,h=w*1160/1080,x=540-w/2,y=323.0
    state{shadow(0.53,44,21);box(x-16,y-16,w+32,h+32,18,milk)}
    image("poster",540,y+h/2,w)
    let active=ramp(t,3.52,3.76)*(1-ramp(t,5.23,5.37))
    let a=ramp(t,4.03,5.13)
    group(active){
        ctx.beginPath();ctx.addRect(.init(x:x-16,y:y-16,width:w+32,height:h+32))
        ctx.addRect(.init(x:x,y:y,width:w*a,height:h*(a+0.05*sin(a*D.pi))))
        ctx.setFillColor(col(0,0.5));ctx.drawPath(using:.eoFill)
        let right=x+w*a, lower=y+h*(a+0.05*sin(a*D.pi))
        if a>0 {pen([(x,y),(right,y),(right,lower),(x,lower),(x,y)],white,3)}
        let q=ramp(t,3.46,3.99)
        target(right+(1-q)*241,lower+(1-q)*290)
    }
    let flash=ramp(t,5.17,5.24)*(1-ramp(t,5.24,5.49))
    box(x,y,w,h,0,white,flash*0.92)
    keys(["option","command","A"],t,[3.54],1181,0.91)
    small("先在 Memora 开启记录，再框选",1330,35)
}
func collected(_ t:D){
    title("截图进了历史，",225,83)
    title("桌面没多一个文件。",332,81,honey)
    let a=ramp(t,5.59,6.13)
    let w=970.0
    image(t<6.32 ? "captured":"ready",540,749+(1-a)*54,w,0,1.25)
    let p=ramp(t,5.98,6.31)
    group(p){
        place(540,1191+25*(1-p)){
            box(-266,-46,532,92,46,0xfafafa)
            oval(-218,0,20,20,0x2fbb60)
            pen([(-227,0),(-221,7),(-209,-6)],white,4)
            text(toast,22,0,35,ink,.medium)
        }
    }
}
func find(_ t:D){
    let q=ramp(t,9.18,9.58)
    group(1-q){title("要用的时候，",233,93)}
    reveal(q){title("搜海报上的「天台」",230,86)}
    let move=ramp(t,9.29,10.13)
    let s=0.919+0.258*move, x=540+133*move,y=701+11*move
    let name=t<9.61 ? "history":t<9.91 ? "search0":"search1"
    image(name,x,y,1064*s,0,1.1)
    let Y=ramp(t,11.05,11.4)
    group(1-Y){
        keys(["shift","command","V"],t,[8.57],1203,0.88)
        small("打开 Memora",1333,39)
    }
    reveal(Y){keys(["command","Y"],t,[12.26],1203,0.88); small("预览原图",1333,39)}
    let mark=ramp(t,10.14,10.51)
    if mark>0 {
        state{
            let cx=x-405*s,cy=y-260*s
            clip(cx-85,cy-61,162*mark,122)
            loop(cx,cy,137,72,-0.08,red,5)
        }
    }
    let p=ramp(t,9.94,10.74)
    group(ramp(t,9.9,10.13)*(1-ramp(t,11.93,12.26))){
        pointer(796-498*p,674+71*p-80*sin(p*D.pi),0.95)
    }
}
func copyText(_ t:D){
    title("时间和地点都能复制",204,79)
    let z=ramp(t,13.3,14.33)
    let s=mix(0.826,0.902,z),x=540.0,y=842-250*z
    // Reframe the same native preview around its copy button and recognized text.
    state {
        clip(34,294,1012,1084,30)
        image("preview",x,y,1096*s,0,0.8)
    }
    let px=x+418*s, py=y+188*s
    let a=ramp(t,14.06,14.42)
    group(a){loop(px,py,197*s,82*s,-0.08,red,6)}
    let p=ramp(t,13.04,14.69)
    group(ramp(t,12.77,13.15)){
        mouse(mix(477,px+24*s,p),mix(766,py+16*s,p)+110*sin(p*D.pi),t,14.98)
    }
    reveal(ramp(t,14.29,14.65)){small("点「复制文字」",1295,52)}
}
func reply(_ t:D){
    bubble("周六那场电影几点来着？",292,632,false,1)
    let ins=ramp(t,16.66,16.88)
    let w=880.0,h=102+192*ins
    let b=ramp(t,17.64,17.97)
    group(1-b){
        box(100,490,w,h,45,white,0.98)
        if t<16.72 {
            box(147,513,4,55,1,blue)
        } else {
            state{
                clip(100,490,w,h,45)
                for (i,s) in result.enumerated(){text(s,143,551+85*D(i),50,ink,.medium,0,-0.5)}
            }
        }
        place(918,490+h-55){
            oval(0,0,35,35,blue)
            pen([(-14,0),(0,-14),(14,0)],white,5)
            pen([(0,-14),(0,15)],white,5)
        }
    }
    reveal(b){
        box(459,433,528,305,58,blue)
        curve([978,687,979,715,983,729,1002,738,968,742,943,738,932,723],blue,2,blue)
        for (i,s) in result.enumerated(){text(s,504,497+D(i)*86,52,white,.medium,0,-0.6)}
    }
    group(1-b){
        keys(["command","V"],t,[16.69],1165,0.91)
        small("粘到聊天框，核对一下",1301)
    }
    group(ramp(t,17.21,17.43)*(1-ramp(t,17.68,17.84))){
        mouse(824+102*ramp(t,17.16,17.58),876-139*ramp(t,17.16,17.58),t,17.65)
    }
    reveal(ramp(t,17.96,18.28)){
        image("icon",315,1177,120)
        text("Memora",395,1176,88,milk,.bold,0,-2.8)
        text("Mac 截图，不用堆桌面了",540,1302,46,milk,.medium)
    }
}
func cover(){
    screen{
        back(1.4)
        brand()
        title("Mac 截图",272,131)
        title("不用堆满桌面了",428,129,honey)
        rule(82,529,775,1,honey)
        place(686,913,1,0.083){
            state{shadow(0.32,42,17);box(-310,-333,620,666,8,white)}
            image("poster",0,0,612)
        }
        place(358,1062,1,-0.071){
            image("compact",0,0,611,0,1.5)
            loop(-211,-190,97,54,-0.07,red,5)
            pointer(-84,27,1.17)
        }
    }
}
func film(_ t:D){
    randomState=91
    screen {
        back(t)
        let cuts=[-1.0,2.86,5.65,8.24,12.37,15.82,22.0]
        for i in 0...5 {
            let a=ramp(t,cuts[i]-0.03,cuts[i]+0.28),b=ramp(t,cuts[i+1]-0.21,cuts[i+1]+0.04)
            group(a*(1-b)){
                place(540,720+76*(1-a)-49*b,1-0.036*(1-a)-0.033*b){
                    place(-540,-720){
                        switch i {
                        case 0:intro(t)
                        case 1:grab(t)
                        case 2:collected(t)
                        case 3:find(t)
                        case 4:copyText(t)
                        default:reply(t)
                        }
                    }
                }
            }
        }
        group(ramp(t,2.87,3.26)*(1-ramp(t,15.56,15.86))){brand()}
    }
}
if CommandLine.arguments.contains("--practice"){practice();exit(0)}
if CommandLine.arguments.contains("--check"){
    cover();png(ctx.makeImage()!,dest+"封面.png")
    for (i,t) in [1.98,3.57,4.69,7.05,8.68,10.92,12.06,12.97,14.94,16.67,17.18,19.0].enumerated(){
        film(t);png(ctx.makeImage()!,out+"frame\(i).png")
    }
} else {
    for i in 0..<(fps*total){autoreleasepool{
        film(D(i)/D(fps))
        FileHandle.standardOutput.write(Data(bytesNoCopy:ctx.data!,count:W*H*4,deallocator:.none))
    }}
}
func practice(){
    screen{
        back(1.45)
        brand()
        text("截图练习  ·  虚构活动",1002,104,31,milk,.medium,1)
        title("试试找回这张海报",226,83)
        let w=695.0,h=w*1160/1080
        let x=540-w/2,y=338.0
        state{shadow(0.37,34,23);box(x-5,y-5,w+10,h+10,3,white)}
        image("poster",540,y+h/2,w)
        for i in [-1.0,1.0]{for j in [-1.0,1.0] {
            let tx=540+i*(w/2+26),ty=y+h/2+j*(h/2+26)
            pen([(tx-45*i,ty),(tx,ty),(tx,ty-45*j)],milk,6)
        }}
        small("在 Mac 上打开 Memora，点「开启记录」",1183,40)
        text("⌥⌘A 框选海报   →   ⇧⌘V 搜「天台」",540,1285,52,honey,.semibold,0.5,-1.6)
    }
    png(ctx.makeImage()!,dest+"试用卡.png")
}
