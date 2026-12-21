import AppKit
import CoreText

// Coordinates are screen points with origin at the top left.
let W=1080, H=1440
let cs=CGColorSpace(name: CGColorSpace.sRGB)!
let ctx=CGContext(data:nil,width:W,height:H,bitsPerComponent:8,bytesPerRow:4*W,space:cs,
                  bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
typealias D = Double
let out="build/catnotes/"
let ink=0x212120, muted=0x504f46, white=0xffffff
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
let dest="Launch/小红书-第四篇/小猫手记/"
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
let blue=0x154ace, warm=0xfffdf4, butter=0xffed9b, red=0xec4826
let source="Tools/Promo/CatNotes/Inputs/"
for key in ["note","search0","preview0"] {imgs[key]=load(source+key+".png")}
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
// Pen strokes in a 100 unit em. Each stroke is a series of cubic curves.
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
let glyphs:[Character:[[D]]]=[
    "搜":[[5,35,12,33,23,31,31,28],[17,9,18,28,23,63,21,86,20,91,16,88,9,82],[4,64,12,59,24,53,32,45],
        [51,15,47,18,41,20,38,21,38,29,39,41,40,49],[39,36,43,35,46,34,51,33],
        [71,17,77,16,82,15,88,15,88,23,88,36,87,44],[73,31,77,31,84,30,87,30],
        [41,49,55,47,75,45,87,44],[60,6,60,20,62,50,62,59],
        [38,64,52,62,69,60,84,59,76,73,54,88,32,93],[49,68,60,79,79,87,96,89]],
    "图":[[10,14,11,36,12,68,13,92],[12,15,29,11,71,10,90,9,90,23,90,68,88,91],[14,90,32,89,68,86,88,87],
        [46,21,43,28,37,36,30,42],[42,29,48,28,60,27,69,26,60,41,45,51,25,59],
        [39,37,50,45,62,50,80,54],[47,57,50,58,55,60,58,62],[39,68,48,69,58,72,65,76]],
    "里":[[20,16,21,24,21,39,23,51],[21,17,35,15,59,12,79,12,79,23,77,38,76,49],
        [22,34,38,32,53,30,76,29],[23,52,42,50,59,49,76,48],
        [48,17,50,34,51,61,50,84],[17,70,31,67,66,65,80,64],[5,90,29,87,66,84,95,85]],
    "的":[[28,9,25,14,22,22,17,27],[9,30,10,46,12,62,13,86],[10,30,22,27,31,26,42,25,43,36,42,62,42,80],
        [12,54,20,53,29,50,41,50],[13,82,23,80,30,79,41,78],
        [65,8,63,18,55,34,49,43],[58,28,68,26,82,24,92,25,92,49,91,70,84,87,81,94,75,90,65,84],
        [58,51,62,54,66,58,70,63]],
    "字":[[43,6,45,9,48,13,50,17],[12,25,11,31,9,37,6,43],
        [15,26,33,22,72,20,93,20,90,26,87,31,83,36],
        [29,43,43,41,57,40,70,39,66,44,58,50,51,54],
        [50,54,54,63,56,79,50,90,47,94,41,91,33,85],
        [8,65,32,61,70,58,93,59]],
    "小":[[50,10,52,26,53,59,51,86,50,94,41,88,33,83],[23,36,19,46,14,56,7,62],[74,33,81,40,87,51,92,61]],
    "猫":[[34,9,27,18,16,30,5,36],[7,13,27,29,32,52,28,82,26,95,17,90,11,86],
        [25,46,20,53,12,61,5,65],[39,26,55,23,78,21,94,20],[52,9,53,18,54,28,55,35],[80,6,79,16,77,28,75,34],
        [42,48,43,58,43,77,44,92],[43,47,57,45,74,43,91,43,91,59,90,76,88,90],[44,68,56,66,76,65,88,64],
        [67,47,67,59,67,71,66,87],[44,90,55,89,73,87,87,87]]
]
func hand(_ letters:String,_ x:D,_ y:D,_ em:D,_ c:Int=blue,_ w:D=7.5,_ rotation:D=0) {
    place(x,y,em/100,rotation) {
        for (j,letter) in letters.enumerated(){
            let dx=D(j)*103
            place(dx+1,D([0,2,-1,2,-1][j%5]),1,[0.013,-0.049,0.025,-0.014,0.04][j%5]){
                for p in glyphs[letter]! {stroke(p,c,w*(0.9+random()*0.17))}
            }
        }
    }
}
func paper(_ c:Int){
    box(0,0,1080,1440,0,c)
}
func grain(_ amount:D=1) {
    let p=ctx.data!.assumingMemoryBound(to:UInt8.self)
    for i in 0..<(W*H){
        let v=Int((random()+random()-1)*amount*10)
        for j in 1...3{p[i*4+j]=UInt8(clamping:Int(p[i*4+j])+v)}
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
func note(_ w:D) {
    let h=w*466/910
    state {shadow(0.16,33,16);box(-w/2,-h/2,w,h,12,white)}
    state{
        ctx.addPath(CGPath(roundedRect:CGRect(x:-w/2,y:-h/2,width:w,height:h),cornerWidth:12,cornerHeight:12,transform:nil))
        ctx.clip();image("note",0,0,w)
    }
}
func cover(){
    paper(0xfff2b2)
    text("Mac 截图太多？",84,208,113,ink,.heavy,0,-4)
    hand("搜图里的字",80,330,162,blue,8.0,-0.048)
    place(544,1033,1,-0.044){
        place(98,-320,3.28,0.058){cat()}
        popMarks(337,-406,1.07)
        note(900)
        place(-70,-233,2.16,-0.04){paw()}
        place(270,-229,2.14,0.12){paw()}
        loop(132,-128,99,70,-0.115,red,5.5)
    }
}
func draw(_ name:String,_ f:()->Void){
    screen(f)
    grain(0.58)
    png(ctx.makeImage()!,dest+"配图/"+name+".png")
}
draw("01-封面",cover)
func tip(_ s:String,_ x:D,_ y:D) {
    text(s,x,y,39,ink,.medium,0,-0.3)
}
func second(){
    paper(0xfffcf2)
    text("只记得",75,178,96,ink,.bold,0,-4)
    hand("小猫",367,112,122,blue,7.8,-0.045)
    text("俩字",646,178,96,ink,.bold,0,-4)
    tip("按 ⇧⌘V 打开 Memora，搜「小猫」。",84,306)
    place(80,404){
        let w=1335.0,k=w/1080
        image("search0",w/2,324*k,w,0,0.76)
        loop(127*k,64*k,105*k,71*k,-0.09,red,5.2)
        arrow([725,229,791,192,740,133,694,175,650,218,707,417,308,340])
        place(903,454,2.23,-1.39){cat(true)}
        place(986,591,1.59,-1.4){paw()}
        place(981,347,1.61,-1.49){paw()}
    }
    stroke([101,1350,163,1345,268,1345,304,1349],0xfde582,21)
    tip("先开启记录，再用 ⌥⌘A 截图。",84,1332)
}
func third(){
    paper(0xfffcf2)
    text("图里的字也能复制",76,179,97,ink,.bold,0,-3)
    stroke([606,244,650,231,736,229,802,231],blue,7)
    tip("按 ⌘Y 预览，点一下「复制文字」。",84,308)
    let x=78.0,y=404.0,w=924.0,k=w/1080
    let start=234.0,stop=1290.0,h=(stop-start)*k
    state {shadow(0.135,44,20);box(x,y,w,h,23,white)}
    state{
        ctx.addPath(CGPath(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerWidth:23,cornerHeight:23,transform:nil))
        ctx.clip()
        image("preview0",540,y+(675-start)*k,w)
    }
    let bx=x+964*k, by=y+(878-start)*k
    loop(bx,by,168,87,-0.08,red,6.4)
    pointer(bx+41,by+15)
    place(811,1263,1.52,0.103){cat(true)}
    popMarks(932,1216,0.65)
}
draw("02-搜小猫",second)
draw("03-复制文字",third)
