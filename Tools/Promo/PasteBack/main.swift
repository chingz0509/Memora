import AppKit
import CoreText

// Coordinates are screen points with origin at the top left.
let W=1080, H=1440, fps=30
let cs=CGColorSpace(name: CGColorSpace.sRGB)!
let ctx=CGContext(data:nil,width:W,height:H,bitsPerComponent:8,bytesPerRow:4*W,space:cs,
                  bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
typealias D = Double
let out="build/paste-back/"
let ink=0x1c1c20, blue=0x1747d7, muted=0x595745, white=0xffffff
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
func cat(_ wink:Bool=false){
    curve([-61,2,-61,-9,-65,-46,-60,-48,-55,-51,-36,-41,-24,-33,-13,-36,11,-36,22,-34,35,-42,49,-52,54,-49,60,-43,61,-25,60,-7,85,60,-73,69,-61,2],ink,3.6,warm)
    for i in [-1.0,1.0] {
        if i==1 && wink {stroke([19,7,23,1,29,1,33,6],ink,2.8)}
        else {oval(i*26,4,3.3,4.9,ink)}
        oval(i*36,16,7.1,4.4,0xff9d7c)
        stroke([51*i,8,56*i,7,66*i,6,75*i,5],ink,2.5)
        stroke([51*i,16,58*i,16,65*i,18,72*i,21],ink,2.5)
    }
    stroke([-11,13,-8,18,-3,17,0,11,4,18,9,18,12,12],ink,2.7)
    pen([(-3,7),(3,7),(0,11)],ink,1.7,ink)
    for x in [-10.0,0,10] {stroke([x-2,-33,x-1,-30,x,-26,x,-22],ink,3)}
}
func paw(){
    curve([-21,3,-21,-9,-14,-17,0,-17,14,-17,23,-9,21,4,19,14,10,14,-1,14,-14,14,-21,12,-21,3],ink,3.1,warm)
    for x in [-7.0,6]{stroke([x,13,x-1,11,x-1,8,x,5],ink,2)}
}
func popMarks(_ x:D,_ y:D,_ s:D=1) {
    place(x,y,s,-0.2){
        stroke([0,3,2,-11,4,-24,4,-40],blue,9)
        stroke([23,13,31,2,40,-8,53,-19],blue,9)
        stroke([38,35,52,33,62,32,72,32],blue,9)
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
let dest="Launch/小红书-第四篇/找回上一条/"
let paper=0xfff4bc
let total=18
for n in ["slip","first","start","wrong","blank","right","preview","selected","query0","query1","query2"]+(0...5).map({"extra\($0)"}) {imgs[n]=load(out+n+".png")}
let result=(try! String(contentsOfFile:out+"result.txt",encoding:.utf8)).components(separatedBy:"\n")
func clip(_ x:D,_ y:D,_ w:D,_ h:D,_ r:D=0){
    ctx.addPath(CGPath(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerWidth:r,cornerHeight:r,transform:nil));ctx.clip()
}
// Light paper grain is generated once and stationary through cuts.
screen{ box(0,0,1080,1440,0,paper) }
let px=ctx.data!.assumingMemoryBound(to:UInt8.self)
for i in 0..<(W*H) {
    let delta=Int((random()+random()-1)*10)
    for j in 1...3 {px[4*i+j]=UInt8(clamping:Int(px[4*i+j])+delta)}
}
let stock=ctx.makeImage()!
func backdrop(){
    state {ctx.translateBy(x:0,y:1440);ctx.scaleBy(x:1,y:-1);ctx.draw(stock,in:CGRect(x:0,y:0,width:W,height:H))}
    image("icon",106,104,85)
    text("Memora",157,104,40,ink,.bold,0,-1.25)
    text("新版预览",1000,104,30,ink,.medium,1,1)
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
func line(_ s:String,_ y:D,_ size:D=95,_ color:Int=ink){ text(s,76,y,size,color,.heavy,0,-size*0.052) }
func note(_ s:String,_ y:D=1310){text(s,540,y,35,ink,.medium,0.5,-0.35)}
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
func kitty(_ x:D,_ y:D,_ size:D,_ t:D,_ wink:Bool,_ angle:D=0){
    place(x,y,size,angle){
        place(0,1.5*sin(t*3.8),1,0.04*sin(t*2.7)){cat(wink)}
    }
}
func paws(_ x:D,_ y:D,_ s:D){
    for side in [-1.0,1.0]{place(x+side*42*s,y,s*0.88,-side*0.12){paw()}}
}
// Animate two clippings from the actual history panel.
func fragment(_ phone:Bool,_ x:D,_ y:D,_ angle:D,_ scale:D,_ first:Bool=false){
    place(x,y,scale,angle){
        let w:D=446, h:D=416
        state{shadow(0.21,25,14);box(-w/2,-h/2,w,h,30,white)}
        clip(-w/2,-h/2,w,h,30)
        image(first ? "first":"start",phone || first ? 270:-198,-35,1048)
    }
}
func opening(_ t:D){
    line("先复制地址，",242,96)
    reveal(ramp(t,0.77,1.05)){line("再复制手机号。",367,96,blue)}
    let a=pop((t+0.23)/0.69),b=pop((t-0.82)/0.77)
    let slide=ramp(t,0.78,1.25)
    fragment(false,530-228*slide,739-53*slide+(1-a)*350,-0.04-0.066*slide,1.09-0.07*slide,t<0.95)
    if b>0 {fragment(true,782+(1-b)*326,780+(1-b)*238,0.077+0.16*(1-b),1.06)}
    let catIn=ramp(t,0.92,1.32)
    group(catIn){
        kitty(870,485+28*(1-catIn),1.43,t,false,0.13)
        place(864,555,1,0.08){paws(0,0,1.4)}
    }
    keys(["command","C"],t,[0.24,1.09],1178)
}
func edit(_ t:D){
    let wrong=ramp(t,2.7,3.03)
    let fix=ramp(t,4.06,4.36)
    let ok=ramp(t,4.98,5.28)
    group(1-fix){
        line("一粘贴，",236,100)
        reveal(wrong){line("地址呢？",366,118,blue)}
    }
    reveal(fix){
        line("粘贴上一条",270,111)
        rule(299,355,296,ramp(t,4.36,4.8))
    }
    let jolt=max(0,t-2.78)
    let x=540+sin(jolt*50)*24*exp(-jolt*7)
    let y=721.0
    let k=ramp(t,2.52,2.95)
    kitty(835,467-40*k,1.71,t,t>5.28 && t<5.87,0.14-0.35*k+0.27*ok)
    let form = t<2.7 ? "blank":t<3.93 ? "wrong":t<5.0 ? "blank":"right"
    image(form,x,y,954,0,1.25)
    paws(835,481,1.53)
    let p=ramp(t,2.95,3.32)*(1-ramp(t,3.77,3.95))
    if p>0 {
        state{clip(264,610,403*p,155);loop(x-71,702,366,88,-0.019,red,5.4)}
    }
    if ok>0.01 {place(847,708,ok,-0.15){stroke([-24,-3,-18,3,-13,10,-5,18,3,7,21,-16,33,-23],0x168956,9)}}
    group(1-fix){
        keys(["command",t<3.72 ? "V":"Z"],t,[2.67,3.91],1148)
    }
    reveal(fix){
        keys(["command","2"],t,[4.97],1148)
        note("先按 ⇧⌘V 打开面板，直接粘贴需授权",1317)
    }
}
// Hand-lettered headline. Each 上 lands separately with a new history item.
func again(_ x:D,_ y:D,_ em:D,_ t:D){
    for i in 0...2 {
        let p=pop((t-6.7-0.17*D(i))/0.48)
        if p<=0.01 {continue}
        place(x+em*(0.5+0.99*D(i)),y+em*0.5-7*D(i),p*em/100,[-0.065,0.026,-0.056][i]){
            stroke([-3,-41,-6,-22,-4,13,-5,37],blue,8.5)
            stroke([-2,-6,11,-8,19,-10,32,-10],blue,8.3)
            stroke([-45,40,-16,36,8,34,43,35],blue,8.4)
        }
    }
}
func shelf(_ key:String,_ zoom:D=1){
    // Keep the search field under the frame as the camera pushes in.
    let w=979*zoom, x=540+(zoom-1)*375, y=724+(zoom-1)*32
    image(key,x,y,w,0,1.03)
}
func lookup(_ t:D){
    let typed=ramp(t,8.28,8.59)
    let pick=ramp(t,10.69,11.01)
    group(1-typed){
        text("那",74,257,100,ink,.heavy,0)
        again(188,194,118,t)
        text("条呢？",553,256,100,ink,.heavy,0,-5)
    }
    group(1-pick){reveal(typed){line("搜个路名就行。",259,100)}}
    reveal(pick){line("截图也找到了。",252,100)}
    let zoom=1+0.35*ramp(t,8.27,8.92)*(1-ramp(t,9.53,10.13))
    if t<8.28 {
        // Use complete states of the real shelf, keeping the toolbar stationary.
        let keys=["start","extra0","extra1","extra2","extra3","extra4","extra5"]
        let step=max(1,min(6,Int((t-6.92)/0.175)+1))
        if t<6.92 {shelf("start")} else {
            let start=6.92+D(step-1)*0.175
            let phase=ramp(t,start,start+0.15)
            let prev=keys[step-1], now=keys[step]
            shelf(now)
            if phase<1 {
                state {
                    clip(74,550,930,413)
                    box(73,547,937,424,0,0xf1f0f2)
                    let offset=438*phase
                    place(offset,0){shelf(prev)}
                    state{
                        clip(74,550,offset+2,413)
                        place(offset-438,0){shelf(now)}
                    }
                }
            }
        }
    } else {
        let n=t<8.85 ? "extra5":t<9.05 ? "query0":t<9.26 ? "query1":t<11.33 ? "query2":"selected"
        state {clip(0,300,1080,870);shelf(n,zoom)}
    }
    group(1-typed){keys(["shift","command","V"],t,[6.81],1193,0.94)}
    group(typed*(1-pick)){
        // Mark the search phrase below the panel.
        place(0,0){
            text("月亮路",540,1229,80,blue,.bold,0.5,2)
            rule(408,1291,271,ramp(t,8.86,9.36))
        }

    }
    let move=ramp(t,10.03,11.22)
    group(ramp(t,10.04,10.36)*(1-ramp(t,11.55,11.92))){
        // Arrow keys change the shelf selection, the pointer indicates the matched words.
        pointer(1060-move*339,930-move*106-82*sin(move*3.14),0.78)
    }
    group(pick){
        if t<11.65 {keys(["→"],t,[11.3],1189,0.88)}
        else {reveal(ramp(t,11.64,11.8)){keys(["command","Y"],t,[12.05],1189,0.9)}}
    }
}
func detail(_ t:D){
    line("图里的字也能复制",235,89)
    let z=ramp(t,12.88,13.75)
    let k=mix(0.894,0.998,z)
    let x=540-11*z, y=816+46*z
    state{clip(0,280,1080,1160)
        image("preview",x,y,980*k,0,1.0)
    }
    let m=ramp(t,12.47,13.85)
    let tx=x+392*k,ty=y+180*k
    let r=ramp(t,13.55,13.92)
    group(r){loop(x+374*k,y+168*k,197*k,78*k,-0.081,red,5)}
    group(ramp(t,12.27,12.61)){
        mouse(mix(611,tx,m)-81*sin(m*D.pi),mix(565,ty,m)+72*sin(m*D.pi),t,14.21)
    }
}
func pasted(_ t:D){
    line("粘过来，",243,96)
    line("一字不用敲。",365,103,blue)
    // The pasted lines come from the OCR copy action.
    let x=540.0, y=771.0
    kitty(841,497,1.66,t,t>16.08 && t<16.58,-0.075)
    state {shadow(0.2,44,20);box(74,542,932,450,35,0xfffefa)}
    paws(839,542,1.54)
    text("备忘录",x,y-170,33,ink,.semibold)
    for (i,c) in [0xfb6158,0xfabd31,0x27c741].enumerated(){oval(124+39*D(i),y-171,12,12,c)}
    box(119,650,842,2,0,0xecebe5)
    let yes=t>=15.46
    if yes {
        for (j,s) in result.enumerated(){text(s,142,727+90*D(j),j==0 ? 57:51,ink,j==0 ? .bold:.regular,0,-0.8)}
    }
    if t<15.46 || (Int((t-15.46)*2.2)%2==0) {box(yes ? 650:141,yes ? 877:695,4,61,1,0xde9d15)}
    group(1-ramp(t,16.32,16.62)){keys(["command","V"],t,[15.42],1176,0.97)}
    let end=ramp(t,16.32,16.68)
    reveal(end){note("Memora  ·  Mac 剪贴板",1160);text("设置方法放评论区啦",540,1237,41,blue,.bold)}

}
func frame(_ t:D){
    randomState=812
    screen {
        backdrop()
        let cuts=[-1.0,2.03,6.58,12.14,14.62,19.0]
        for i in 0...4 {
            let enter=ramp(t,cuts[i]-0.08,cuts[i]+0.24)
            let exit=ramp(t,cuts[i+1]-0.16,cuts[i+1]+0.075)
            group(enter*(1-exit)){
                place(540,720+82*(1-enter)-74*exit,0.965+0.035*enter-0.038*exit){
                    place(-540,-720){
                        switch i {case 0:opening(t);case 1:edit(t);case 2:lookup(t);case 3:detail(t);default:pasted(t)}
                    }
                }
            }
        }
    }
}
func cover(){
    screen {
        backdrop()
        line("Mac 上怎么粘贴",287,105)
        again(75,392,154,10)
        text("条？",554,464,151,ink,.heavy,0,1)
        rule(91,571,407,1)
        kitty(827,677,2.02,0.26,false,0.09)
        popMarks(969,621,0.68)
        image("query2",540,1044,963,-1.8,1.24)
        place(830,750,1,-0.034){paws(0,0,1.76)}
        pointer(407,1087,1.21)
    }
}
if CommandLine.arguments.contains("--check") {
    cover();png(ctx.makeImage()!,dest+"封面.png")
    for (i,t) in [0.35,1.61,3.54,4.99,5.64,7.85,9.35,10.54,11.97,12.67,14.25,16.1,17.1].enumerated(){
        frame(t);png(ctx.makeImage()!,out+"frame\(i).png")
    }
} else {
    for i in 0..<(fps*total) {autoreleasepool{
        frame(D(i)/D(fps))
        FileHandle.standardOutput.write(Data(bytesNoCopy:ctx.data!,count:W*H*4,deallocator:.none))
    }}
}
