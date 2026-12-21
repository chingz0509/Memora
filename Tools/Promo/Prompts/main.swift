import AppKit
import CoreText

// Coordinates are screen points with origin at the top left.
let W=1080, H=1440, fps=30
let cs=CGColorSpace(name: CGColorSpace.sRGB)!
let ctx=CGContext(data:nil,width:W,height:H,bitsPerComponent:8,bytesPerRow:4*W,space:cs,
                  bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
typealias D = Double
let out=Prompts.root
let ink=0x111933, blue=0x1856ea, muted=0x4a5872, white=0xffffff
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
for i in 0...3 {imgs["s\(i)"]=load(out+"state\(i).png")}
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
func cat(){
    curve([-60,2, -63,-4,-60,-45,-58,-48, -54,-53,-32,-38,-24,-31, -11,-35,10,-36,23,-32, 35,-44,48,-53,53,-48, 58,-42,60,-21,59,-7, 85,63,-74,70,-60,2],ink,5,paper)
    for x in [-1.0,1.0] {
        oval(26*x,4,3.4,5,ink);oval(37*x,16,7,4,0xffab87)
        pen([(x*52,9),(x*72,6)],ink,3);pen([(x*53,17),(x*69,21)],ink,3)
    }
    curve([-11,14,-8,18,-4,19,0,12,4,19,9,18,11,13],ink,3)
    pen([(-3,8),(3,8),(0,12)],ink,2,ink)
    for x in [-10.0,0,10]{pen([(x,-31),(x+1,-22)],ink,4)}
}
func portrait(_ t:D) {
    let wink=1-0.94*exp(-pow((t-1.04)/0.068,2))-0.94*exp(-pow((t-15.54)/0.068,2))
    curve([-80,37,-95,26,-91,-18,-81,-41,-63,-104,49,-113,76,-38,87,-9,92,25,79,33,68,44,-60,51,-80,37],ink,6,ink)
    curve([-83,113,-85,9,71,-17,77,118],ink,5,0x428bff)
    place(-4,0,1,-0.075+0.038*sin(t*3)) {
        oval(0,-9,64,58,paper,5)
        curve([-63,-22,-45,-25,-24,-37,-19,-57,-12,-37,18,-21,62,-18,66,-87,-45,-115,-63,-22],ink,6,ink)
        curve([-15,-80,-27,-96,-47,-95,-51,-85],ink,5)
        for x in [-1.0,1.0]{oval(27*x,-2,4,6*wink,ink);oval(41*x,11,9,5,0xff8665)}
        curve([-10,14,-6,20,4,21,10,12],ink,4)
    }
    place(12,77,0.83,0.09){cat()}
    oval(-38,101,17,13,paper,4);oval(63,99,16,13,paper,4)
    star(-111,-20,0.58+0.09*sin(5*t),-0.15)
    star(111,-48,0.83+0.08*sin(4*t),0.21)
    star(129,-6,0.38,-0.04,white)
}
func motif(_ i:Int) {
    if i==0 {place(0,0,0.64,-0.12){cat()}}
    if i==1 {
        curve([-38,21,-59,51,4,5,20,17,34,28,7,32,38,34],orange,6)
        place(4,-8,1,0.74){
            box(-13,-45,26,72,4,ink);box(-9,-41,18,64,2,gold);box(-9,-42,18,15,2,orange)
            pen([(-11,-27),(11,-27)],ink,4);pen([(-11,24),(0,46),(11,24)],ink,4,paper);pen([(0,44),(0,39)],ink,6)
        }
    }
    if i==2 {
        place(-4,2,1,-0.1) {
            box(-30,-37,65,78,8,ink);box(-26,-33,57,70,5,paper)
            pen([(-14,21),(19,21)],ink,4)
            star(-1,-6,0.65,0.12);star(32,-29,0.74,0.11,0x6198ff)
        }
    }
}
// A light, subtly textured stationery backdrop.
func field()->CGImage {
    let w=1080,h=1440
    let b=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:cs,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    let data=b.data!.assumingMemoryBound(to:UInt8.self)
    var seed:UInt64=1656
    for j in 0..<h {for i in 0..<w {
        let x=D(i)/D(w),y=D(j)/D(h)
        let a=exp(-pow((x+0.07)/0.73,2)-pow((y-0.72)/0.38,2))
        let m=exp(-pow((x-1.07)/0.55,2)-pow((y-0.31)/0.34,2))
        let peach=exp(-pow((x-0.17)/0.55,2)-pow((y-0.04)/0.29,2))
        seed=seed &* 6364136223846793005 &+ 1
        let f=(D(seed>>56)/255-0.5)*5 - (i%54==0 || j%54==0 ? 5:0)
        let rgb=SIMD3<D>(246,248,254)+SIMD3<D>(-65,-35,1)*a+SIMD3<D>(-48,-28,0)*m+SIMD3<D>(9,-12,-38)*peach
        let k=(j*w+i)*4
        for c in 0...2 {data[k+c]=UInt8(min(255,max(0,rgb[c]+f)))}
        data[k+3]=255
    }}
    return b.makeImage()!
}
imgs["paper"]=field()
let copyTimes=[2.85,4.1,5.35], taps=[8.55,9.45,10.35]
let names=["人物","画风","背景"]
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
func hit(_ x:D,_ y:D,_ d:D){
    guard d>=0 && d<0.5 else{return}
    group(1-ramp(d,0.05,0.5)){
        let r=14+58*(1-pow(1-d/0.5,3))
        ctx.setStrokeColor(col(blue));ctx.setLineWidth(5)
        ctx.strokeEllipse(in:CGRect(x:x-r,y:y-r,width:2*r,height:2*r))
        oval(x,y,8,8,blue)
    }
}
func keycaps(_ keys:[String],_ t:D,_ beats:[D],_ caption:String,_ hold:Bool=false){
    let spacing=128.0
    let x0=540-D(keys.count-1)*spacing/2
    for (i,s) in keys.enumerated(){
        let dt=beats.map{t-$0-D(i)*0.035}.filter{$0>=0}.min() ?? 8
        let p=hold ? ramp(t,7.93,8.12)*(1-ramp(t,10.62,10.84)) : ramp(dt,0,0.094)*(1-ramp(dt,0.16,0.37))
        place(x0+D(i)*spacing,1208+p*8) {
            state {shadow(0.18,20,10);box(-55,-48,110,108-8*p,23,0xb3bfd9)}
            box(-55,-50,110,103-6*p,23,0xdde6fc)
            box(-55,-51,110,99,23,white)
            box(-55,-51,110,99,23,blue,p)
            text(s,0,-2,55,p>0.5 ? white:ink,.medium)
        }
    }
    text(caption,540,1325,34,muted,.medium)
}
func header(_ t:D) {
    image("brand",205,113,237)
    let titles:[(D,String,String)]=[
        (-1,"复制 3 段提示词","只粘贴 1 次"),
        (1.65,"选中每一段","分别复制"),
        (5.97,"打开 Memora","找到刚才的 3 段"),
        (7.78,"按住 ⌘","按顺序点选"),
        (10.94,"选中 3 段","合并复制"),
        (12.46,"回到输入框","只粘贴 1 次"),
        (14.67,"3 段提示词","一次粘好了！")]
    for (i,h) in titles.enumerated() {
        let start=h.0,end=i==titles.count-1 ? 24:titles[i+1].0
        if t<start-0.05 || t>end+0.2 {continue}
        for row in 0...1{
            let s=row==0 ? h.1:h.2
            let u=ramp(t,start+0.015+D(row)*0.04,start+0.31+D(row)*0.04)
            let v=ramp(t,end-0.14,end+0.035)
            group(u*(1-v)){
                text(s,85,240+111*D(row)+39*(1-u)-39*v,row==0 ? 82:(i==2 ? 76:94),row==0 ? ink:blue,.heavy,0,-2)
            }
        }
    }
    let lift=1-ramp(t,1.53,2.02)+ramp(t,14.39,14.93)
    group(lift){place(837,327+45*(1-lift)+4*sin(t*4),1.17,-0.08){portrait(t)}}
    group(1-lift){
        let part=t<5.98 ? 1 : t<7.78 ? 2:t<10.94 ? 3:t<12.46 ? 4:5
        text("0\(part) / 05",983,115,29,muted,.medium,1,1)
        for j in 0..<5 {box(755+D(j)*47,153,39,7,3.5,j<part ? blue:0xccd7ed)}
    }
}
func window(_ x:D,_ y:D,_ w:D,_ h:D){
    state {shadow(0.16,54,28);box(x,y,w,h,38,white)}
    box(x,y,w,h,38,white)
}
func note(_ t:D) {
    let show=1-ramp(t,6.04,6.41)
    if show==0{return}
    group(show){
        place(540,792-520*(1-show),0.93+0.07*show) {
            window(-466,-293,932,586)
            for (i,c) in [0xff6159,0xffbe30,0x28c840].enumerated(){oval(-412+35*D(i),-244,11,11,c)}
            text("备忘录",0,-245,31,muted,.semibold)
            let count=copyTimes.filter{t >= $0}.count
            if count>0 {text("已复制 \(count)/3",416,-245,28,blue,.semibold,1)}
            box(-465,-202,930,2,0,0xe8edf5)
            for i in 0...2 {
                let y = -117.0+162*D(i), time=copyTimes[i], d=t-time
                let u=ramp(d,-0.53,-0.085)
                let a=u*(1-ramp(d,0.23,0.51))
                let w=D(Prompts.lines[i].count)*37.4
                if i>0 {box(-413,y-82,826,2,1,0xe8edf5)}
                box(-461,y-79,922,157,15,0xeaf4ff,a*0.63)
                place(-363,y,1+0.15*sin(.pi*ramp(d,0,0.42))) {motif(i)}
                text(names[i],-279,y-33,28,muted,.medium,0)
                box(-282,y-5,(w+4)*u,54,4,0xb5d7ff,1-ramp(d,0.23,0.51))
                text(Prompts.lines[i],-279,y+21,39,ink,.semibold,0)
                if d>=0 {
                    let sc=pop(d/0.55)
                    place(401,y,sc){
                        oval(0,0,20,20,blue);pen([(-9,0),(-3,6),(10,-7)],white,4)
                    }
                }
            }
            group(ramp(t,1.79,2.17)*(1-ramp(t,5.59,5.95))) {
                var x = -279.0, y = -96.0
                for j in 0...2 {
                    let d=t-copyTimes[j]
                    let p=ramp(d,-0.53,-0.085), q=ramp(d,0.22,0.695)
                    x += D(Prompts.lines[j].count)*37.4*(p-q)
                    if j<2 {y += q*162+27*sin(q * .pi)}
                }
                cursor(x,y,0,true)
            }
        }
    }
}
func panel(_ t:D) {
    let intro=ramp(t,6.17,6.51), open=ramp(t,6.94,7.07), end=ramp(t,12.08,12.32)
    if intro==0 || end==1{return}
    let n=taps.filter{t >= $0}.count
    let f=ramp(t,7.73,8.21)
    let merged=ramp(t,11.97,12.42)
    group(intro*(1-end)){
        // The input stays behind the nonactivating shelf.
        group(1-ramp(t,6.96,7.19)){
            place(0,360*(1-intro)){
                window(79,587,922,320)
                text("描述你想画的画面…",151,682,42,0x8994a9,.regular,0)
                box(140,655,5,56,2,blue)
                text("＋",154,835,44,muted,.medium)
                oval(930,835,36,36,0xd5dce9);arrow(930,835)
            }
        }
        if open>0 {
            let a=pop((t-6.96)/0.95)
            let scale=0.87+0.13*a-0.44*merged
            let y=757+416*(1-a)+255*merged
            group(open){
                image("s\(n)",540,y,997*scale,0,1)
            }
        }
        group(f*(1-merged)){
            for i in 0...2 {
                let x=857.0-320*D(i)
                let d=t-taps[i],v=ramp(d,0,0.18)
                let bounce=1+0.15*sin(.pi*ramp(d,0,0.32))
                place(x,482+21*(1-f),bounce) {
                    let c=v>0.45 ? blue:muted
                    oval(-54,0,25,25,v>0.45 ? blue:white)
                    text(String(i+1),-54,-1,32,v>0.45 ? white:c,.bold)
                    text(names[i],24,-1,34,c,.semibold)
                }
            }
            let x=540+317*ramp(t,7.86,8.45)-320*ramp(t,8.75,9.4)-320*ramp(t,9.63,10.29)
            let y=867+140*(1-ramp(t,7.88,8.45))+43*sin(.pi*ramp(t,8.75,9.4))+43*sin(.pi*ramp(t,9.63,10.29))
            group(1-ramp(t,10.63,11.01)){
                var push=0.0
                for (i,at) in taps.enumerated() {
                    hit(857-D(i)*320,867,t-at)
                    push += sin(.pi*ramp(t,at-0.08,at+0.16))
                }
                cursor(x,y,push)
            }
            let q=ramp(t,10.93,11.32)*(1-ramp(t,11.89,12.04))
            group(q){
                text("按点选顺序，用换行分隔",540,1059,34,muted,.medium)
            }
        }
    }
}
func arrow(_ x:D,_ y:D){
    pen([(x,y+15),(x,y-15)],white,5)
    pen([(x-14,y-2),(x,y-16),(x+14,y-2)],white,5)
}
func result(_ t:D){
    let u=ramp(t,12.22,12.49), v=ramp(t,14.02,14.21)
    if u==0{return}
    group(u){
        let y=794-140*(1-u)
        place(540,y,1+0.018*sin(.pi*ramp(t,14.01,14.4))){
            let h=313+173*ramp(t,13.98,14.22)
            let top = -h*0.5
            window(-461,top,922,h)
            let k=ramp(t,13.25,13.34)
            let r=CGRect(x:-461,y:top,width:922,height:h)
            ctx.setStrokeColor(col(blue,k*0.76));ctx.setLineWidth(4)
            ctx.addPath(CGPath(roundedRect:r,cornerWidth:38,cornerHeight:38,transform:nil));ctx.strokePath()
            group(1-v){text("描述你想画的画面…",-386,top+95,42,0x8994a9,.regular,0)}
            group(v){
                for j in 0...2 {text(Prompts.lines[j],-391,top+92+D(j)*88,46,ink,.semibold,0)}
            }
            if t>13.22 && (t<14.58 || Int(t*2.3)%2==0) {
                box(v<0.5 ? -399 : -390+D(Prompts.lines[2].count)*43.5,top+66+v*176,5,54,2,blue)
            }
            text("＋",-389,-top-72,44,muted,.medium)
            oval(390,-top-72,37,37,v>0.5 ? ink:0xd5dce9);arrow(390,-top-72)
            group(ramp(t,12.57,12.84)*(1-ramp(t,13.45,13.84))){
                let z=ramp(t,12.68,13.21)
                hit(-399,top+94,t-13.23)
                cursor(225-624*z,top+94+136*(1-z),0,true)
            }
        }
    }
}
func frame(_ t:D) {
    state{
        ctx.translateBy(x:0,y:D(H));ctx.scaleBy(x:1,y:-1)
        ctx.interpolationQuality = .high
        image("paper",540,720,1080)
        result(t);panel(t);note(t);header(t)
        let captions:[(D,[String],[D],String)]=[
            (-1,["⌘","V"],[],"Mac 剪贴板 · 合并复制"),
            (1.65,["⌘","C"],copyTimes.map{$0-0.12},"先在 Memora 开启记录"),
            (5.97,["⇧","⌘","V"],[6.8],"在输入框里唤出剪贴板"),
            (7.78,["⌘"],[],"从右往左，依次点选三张卡片"),
            (10.94,["⌘","C"],[11.83],"把三段合成一条"),
            (12.46,["⌘","V"],[13.9],"粘贴到绘图工具"),
            (14.67,["⌘","V"],[],"三段按顺序排好，自动换行")]
        for (i,c) in captions.enumerated() {
            let next=i==captions.count-1 ? 24:(i==4 ? 12.19:captions[i+1].0)
            let v=ramp(t,c.0-0.02,c.0+0.23)*(1-ramp(t,next-0.17,next+0.025))
            group(v){place(0,23*(1-v)){keycaps(c.1,t,c.2,c.3,i==3)}}
        }
    }
}
if CommandLine.arguments.contains("--proof"){
    for (i,t) in [0,2.85,4.05,5.54,6.79,7.7,8.71,9.49,10.62,11.92,13.27,14.44,15.3].enumerated() {
        frame(t)
        let dest=CGImageDestinationCreateWithURL(URL(fileURLWithPath:out+String(format:"proof%02d.png",i)) as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(dest,ctx.makeImage()!,nil)
        precondition(CGImageDestinationFinalize(dest))
    }
} else {
    for i in 0..<(fps*17) {autoreleasepool {
        frame(D(i)/D(fps))
        FileHandle.standardOutput.write(Data(bytesNoCopy:ctx.data!,count:W*H*4,deallocator:.none))
    }}
}
