import AppKit
import CoreText

// Coordinates are screen points with origin at the top left.
let W=1080, H=1350, fps=30
let cs=CGColorSpace(name: CGColorSpace.sRGB)!
let ctx=CGContext(data:nil,width:W,height:H,bitsPerComponent:8,bytesPerRow:4*W,space:cs,
                  bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
typealias D = Double
let out="build/promo/"
let ink=0x111933, blue=0x1265ed, muted=0x4a5872, white=0xffffff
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
for n in ["history","night","wide","search1","search2","picked","star","fav"]+Array(0...4).flatMap({["c\($0)","d\($0)"]}) {
    imgs[n]=load(out+n+".png")
}
for name in ["mark", "wordmark", "wordmark-dark"] {
    imgs[name] = load("build/brand/" + name + ".png")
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
func field(_ dark:Bool)->CGImage{
    let w=720,h=900
    let c=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:cs,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    let data=c.data!.assumingMemoryBound(to:UInt8.self)
    func rgb(_ n:Int)->SIMD3<D> {SIMD3(D(n>>16),D(n>>8&255),D(n&255))}
    let colors=(dark ? [0x0d1226,0x152253,0x164da0,0x692f76,0x172346,0x0d1932] : [0xf7f9ff,0xc4d6ff,0x82baff,0xffb6ba,0xaaa3ff,0xffe8d6]).map(rgb)
    for j in 0..<h {for i in 0..<w {
        let x=D(i)/D(w), y=D(j)/D(h)
        var z=colors[0]
        func blend(_ index:Int,_ f:D){ z += (colors[index]-z)*clamp(f) }
        func blob(_ u:D,_ v:D,_ a:D,_ b:D)->D {exp(-pow((x-u)/a,2)-pow((y-v)/b,2))}
        blend(1,blob(0.06,0.07,0.48,0.4)*0.9)
        blend(3,blob(0.89,0.67,0.4,0.3)*0.95)
        blend(2,blob(0.12,0.76,0.4,0.29)*0.82)
        let p=y+0.35*x-0.11*cos(x*4.1)
        blend(4,exp(-pow((p-0.99)/0.155,2))*0.55)
        blend(5,ramp(p,0.98,1.26)*0.85)
        blend(0,0.48*exp(-pow((p-0.815)/0.08,2)))
        let k=(j*w+i)*4
        for b in 0...2 {data[k+b]=UInt8(max(0,min(255,z[b].rounded())))}
        data[k+3]=255
    }}
    return c.makeImage()!
}
imgs["day"]=field(false)
imgs["dusk"]=field(true)
func backdrop(_ t:D,_ dark:Bool=false){
    image(dark ? "dusk":"day",540+sin(0.51*t)*70,675+cos(0.48*t)*80,1260)
}
func brand(_ dark:Bool=false){
    image(dark ? "wordmark-dark" : "wordmark",540,119,280)
}
func lineIn(_ s:String,_ t:D,_ start:D,_ y:D,_ sz:D,_ color:Int){
    let u=ramp(t,start,start+0.46)
    group(u){text(s,540,y+45*(1-u),sz,color,.bold,0.5,-2)}
}
func keycaps(_ keys:[String],_ y:D,_ t:D,_ strikes:[D],_ dim:D=1){
    let w=112.0*dim, step=w+17*dim
    for (i,key) in keys.enumerated(){
        let dt=strikes.map{ t-$0-D(i)*0.035 }.filter{$0 >= 0}.min() ?? 5
        let push=ramp(dt,0,0.085)*(1-ramp(dt,0.105,0.32))
        let x=540+(D(i)-D(keys.count-1)*0.5)*step
        state {
            ctx.translateBy(x:x,y:y+8*push);ctx.scaleBy(x:dim,y:dim)
            state {shadow(0.14,16,9); box(-56,-48,112,108,23,0xb0bfd7)}
            box(-56,-50,112,105-7*push,23,0xd7dfee)
            box(-55,-50,110,100-7*push,22,white)
            box(-55,-50,110,100-7*push,22,blue,push)
            text(key,0,-4*push,53,push>0.52 ? white:ink,.medium)
        }
    }
}
func openCard(_ t:D,_ at:D,_ name:String,_ x:D,_ y:D,_ w:D,_ r:D,_ fade:D){
    let u=pop((t-at)/0.78)
    let a=ramp(t,at,at+0.28)
    group(a*fade){
        image(name, mix(540,x,u),y+(1-u)*260+sin(t*2.2+at)*7,w*(0.72+0.28*u),r*u,1)
    }
}
func opening(_ t:D){
    let fade=1-ramp(t,3.38,3.97)
    if fade<0.001 {return}
    group(fade){
        text("连续复制三次",540,279-30*(1-fade),77,ink,.bold,0.5,-2)
        lineIn("第一条呢？",t,0.34,391,104,blue)
    }
    let a=ramp(t,0.86,1.49), b=ramp(t,1.86,2.5)
    let shift = -335*(1-fade)
    openCard(t,-0.36,"c1",540-244*a,723+48*a-shift,448-65*a,-12*a,fade)
    openCard(t,0.94,"c3",540+247*b,722+48*b-shift,448-65*b,11*b,fade)
    openCard(t,1.94,"c0",540,708-shift,430,0,fade)
    group(fade) { keycaps(["⌘","C"],1126+70*(1-fade),t,[0.27,1,2]) }
}
func history(_ t:D){
    if t<3.68 || t>=12.54 {return}
    let enter=ramp(t,3.68,4.18)
    let zoom=ramp(t,7.32,8.32)
    let leave=ramp(t,12.0,12.48)
    let intro=enter*(1-ramp(t,7.37,7.83))
    group(intro){
        text("调出剪贴板历史",540,296+50*(1-enter),84,ink,.bold,0.5,-2)
        text("开启记录后，按下",540,421+90*(1-ramp(t,4.66,5.26)),41,muted,.medium)
        keycaps(["⇧","⌘","V"],555+232*(1-ramp(t,4.66,5.26)),t,[4.95])
    }
    let p=pop((t-5.03)/1.02)
    let width=mix(1000,1940,zoom)
    let x=mix(540,1070,zoom)
    let y=mix(932+480*(1-p),752,zoom)+660*leave
    let which = t<8.65 ? "history" : t<8.91 ? "search1" : t<10.98 ? "search2":"star"
    group(ramp(t,5.03,5.4)*(1-leave)){
        image(which,x,y,width,0,1)
    }
    let caption=1-ramp(t,10,10.44)
    group(caption) {lineIn("搜一下「东京」",t,7.7,263,80,ink)}
    group(1-leave) {lineIn("一键收藏清单",t,10.22,263,78,ink)}
    group((1-leave)*ramp(t,10.15,10.59)) {keycaps(["⌘","D"],1240,t,[10.9],0.85)}
    group(ramp(t,9.02,9.4)*caption) {text("找到了！",540,1234,52,blue,.bold)}
    if t>8.15 && t<9.58 && Int(t*4)%2==0 {
        let k=t<8.65 ? 210.0 : t<8.91 ? 226:241
        box(x-width/2+k*width/800,y-140*width/800,4,45,2,blue)
    }
    let burst=(t-11.02)/0.56
    if burst>0 && burst<1 {
        group(1-ramp(burst,0.36,1)){
            for i in 0..<8 { state {
                ctx.translateBy(x:495,y:603)
                ctx.rotate(by:D(i)*tau/8)
                box(-3,35+40*burst,6,20*(1-burst),3,0xfaa315)
            }}
        }
    }
}
func paper(_ t:D,_ y:D){
    let paste=ramp(t,14.58,14.79)
    state {
        ctx.translateBy(x:540,y:y)
        state {shadow(0.16,42,23);box(-421,-231,842,462,34,white)}
        for (i,c) in [0xff6059,0xffbe30,0x28c840].enumerated(){
            box(-384+32*D(i),-201,21,21,10.5,c)
        }
        text("备忘录",0,-191,28,muted,.medium)
        box(-420,-152,840,1,0,0xdde1ed)
        text("周末出发", -350,-74,53,ink,.bold,0)
        if paste>0 {
            group(paste){
                for (i,s) in ["东京旅行清单","01  富士山日出","02  镰仓海岸"].enumerated(){
                    text(s,-350,15+D(i)*70,42,ink,.regular,0)
                }
            }
        }
        if Int(t*2.6)%2==0 || (t>14.5 && t<15.05){
            box(paste<0.5 ? -350:-82,paste<0.5 ? -10:127,4,54,2,0xe2a310)
        }
    }
}
func pasteScene(_ t:D){
    if t<12.08 || t>=16.65 {return}
    let u=ramp(t,12.08,12.65), v=ramp(t,13.08,13.79), out=ramp(t,16.14,16.59)
    group(u*(1-ramp(t,13.13,13.45))){
        text("按回车，复制清单",540,321+45*(1-u),76,ink,.bold,0.5,-2)
        let hit=ramp(t,12.93,13.08)
        image("picked",540,734+200*(1-u)-110*v,444*(1-0.06*hit-0.41*v),0,1)
        keycaps(["↩"],1120,t,[12.94])
    }
    group(ramp(t,13.45,13.78)*(1-out)){
        text("再粘贴到备忘录",540,321+45*(1-v),78,ink,.bold,0.5,-2)
        paper(t,714+180*(1-v)-100*out)
        keycaps(["⌘","V"],1120,t,[14.48])
    }
}
func night(_ t:D){
    let u=ramp(t,16.04,16.64)
    if u==0 {return}
    let out=ramp(t,19.74,20.24)
    group(u){
        backdrop(t,true)
        brand(true)
        group(1-out) {
            lineIn("图片、颜色、文件",t,16.18,298,79,white)
            lineIn("也能找回来。",t,16.48,411,88,0x8dbaff)
            let travel = 0.65*ramp(t,16.87,19.37) + 0.35*clamp((t-16.87)/2.5)
            let size=2060.0
            image("night",mix(1094,-15,travel),828+200*(1-u),size,0,1)
        }
    }
}
func endCard(_ t:D){
    if t<19.72{return}
    let u=ramp(t,19.72,20.22)
    let p=pop((t-19.79)/1.04)
    group(u){
        backdrop(t)
        image("mark",540,392+100*(1-p),306*p,0,0.65)
        lineIn("Memora",t,20.06,650,129,ink)
        lineIn("让复制拥有记忆。",t,20.25,799,65,blue)
        let c=ramp(t,20.73,21.3)
        group(c){
            text("想试试？我发你内测版。",540,1055+35*(1-c),44,ink,.semibold,0.5,-1)
            text("Apple 芯片 Mac  ·  macOS 14 及以上",540,1148,31,muted,.medium)
        }
    }
}
func frame(_ t:D){
    ctx.saveGState()
    ctx.translateBy(x:0,y:D(H));ctx.scaleBy(x:1,y:-1)
    ctx.interpolationQuality = .high
    if t<16.64{
        backdrop(t)
        brand()
        opening(t)
        history(t)
        pasteScene(t)
    }
    if t<20.32 {night(t)}
    endCard(t)
    ctx.restoreGState()
}
if CommandLine.arguments.contains("--proof"){
    for (i,t) in [0.1,1.68,2.96,4.7,6.65,8.37,9.52,11.22,12.88,14.1,15.42,16.96,18.15,19.55,22.0].enumerated() {
        frame(t)
        let path=String(format:"proof%02d.png",i)
        let dest=CGImageDestinationCreateWithURL(URL(fileURLWithPath:out+path) as CFURL,"public.png" as CFString,1,nil)!
        CGImageDestinationAddImage(dest,ctx.makeImage()!,nil)
        CGImageDestinationFinalize(dest)
    }
} else {
    for i in 0..<(fps*24) {
        autoreleasepool {
            frame(D(i)/D(fps))
            FileHandle.standardOutput.write(Data(bytesNoCopy:ctx.data!,count:W*H*4,deallocator:.none))
        }
    }
}
