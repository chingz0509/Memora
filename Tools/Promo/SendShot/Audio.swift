import Foundation

// Original keyboard and pointer score for the send-shot demo. Stereo 48kHz floating-point mix.
let hz = 48000, n = 17 * hz
let pi2 = 2.0 * Double.pi
var l = [Double](repeating:0,count:n), r = l
var seed:UInt64 = 3207
func noise()->Double {
    seed = seed &* 6364136223846793005 &+ 1442695040888963407
    return Double(seed >> 32) / 2147483648 - 1
}
func play(_ at:Double,_ duration:Double,_ pan:Double=0,_ value:(Double)->Double) {
    let i0 = Int(at*Double(hz))
    let left=sqrt((1-pan)*0.5),right=sqrt((1+pan)*0.5)
    for i in 0..<Int(duration*Double(hz)) {
        let j=i0+i
        if j<0 || j>=n {continue}
        let t=Double(i)/Double(hz)
        let s=value(t)*min(1,(duration-t)*75)
        l[j]+=s*left
        r[j]+=s*right
    }
}
func freq(_ key:Int)->Double {440*pow(2,Double(key-69)/12)}
func keys(_ at:Double,_ key:Int,_ amp:Double,_ pan:Double,_ hold:Double) {
    let f=pi2*freq(key)
    play(at,hold,pan){t in
        let p=f*t, a=1-exp(-180*t)
        let clean=0.6*sin(p+0.7*sin(2*p)*exp(-7*t))+0.32*sin(p*1.0014)
        let chime=sin(p*3.002)*0.14*exp(-5*t)+sin(2*p)*0.25*exp(-3*t)
        return (clean+chime)*amp*a*exp(-2.1*t/hold)*min(1,(hold-t)*3)
    }
}
func pluck(_ at:Double,_ key:Int,_ amp:Double,_ pan:Double=0){
    let f=pi2*freq(key)
    play(at,1.02,pan){t in
        let p=f*t
        let s=sin(p+1.75*exp(-27*t)*sin(p*1.002))
        let b=sin(2.002*p)*0.22*exp(-4*t)+sin(3.99*p)*0.07*exp(-12*t)
        return amp*(s+b)*exp(-5.9*t)*(1-exp(-490*t))
    }
    keys(at+0.375,key,amp*0.16,pan > 0 ? -0.73:0.73,0.64)
}
func low(_ at:Double,_ key:Int,_ duration:Double) {
    let f=pi2*freq(key)
    play(at,duration){t in
        let p=t*f
        return (sin(p)+0.32*sin(2*p)+0.115*sin(3*p))*0.194*exp(-1.3*t)*(1-exp(-28*t))*min(1,10*(duration-t))
    }
}
func click(_ at:Double,_ k:Double) {
    for i in 0...1 {
        let f=pi2*k*(i==0 ? 485:680)
        let a=(i==0 ? 0.185:0.093)
        play(at+Double(i)*0.069,0.106,-0.12){t in
            let c=0.62*sin(f*t)+0.43*sin(2.75*f*t)+0.32*sin(5.8*f*t)
            return a*(c*exp(-89*t)+noise()*exp(-170*t))
        }
    }
}
func sweep(_ end:Double,_ len:Double,_ amp:Double) {
    var lp=0.0, smooth=0.0
    play(end-len,len+0.28){t in
        let u=min(1,t/len)
        let envelope=pow(u,2.5)*exp(-max(t-len,0)*14)
        lp += (noise()-lp)*(0.05+0.115*u)
        smooth += 0.024*(lp-smooth)
        return amp*(lp-smooth)*envelope
    }
}
// Four-bar call and response on muted electric keys. Light mechanical Foley marks every action.
let progression=[[41,57,60,64,67],[40,55,59,62,67],[38,53,57,60,64],[43,53,57,62,65],
                 [41,57,60,64,67],[45,55,60,64,71],[43,53,57,62,65],[36,55,59,62,64]]
for (i,notes) in progression.enumerated() {
    let at=Double(i)*2.07
    low(at,notes[0],1.45)
    if i<7 {low(at+1.55,notes[0]+12,0.40)}
    for j in 1...4 {
        keys(at+0.017*Double(j),notes[j],0.071,(Double(j)-2)*0.27,i==7 ? 2.45 : 1.75)
        if i<7 {keys(at+1.29+0.01*Double(j),notes[j],0.039,0.3,0.65)}
    }
}
for (t,note) in [(0.05,76),(0.56,79),(1.07,81),(1.84,76),(2.6,79),(3.11,74),(3.94,71),(4.66,72),(5.02,76),(6.08,77),(6.73,74),(7.1,79),(7.99,77),(8.77,81),(9.81,76),(10.08,79),(11.4,76),(11.97,72),(12.43,74),(13.67,77),(14.22,74),(14.71,76),(15.19,79),(15.53,84)]{
    pluck(t,note,0.096,sin(t*0.81)*0.4)
}
for t in [3.93,5.01,5.55,7.91,8.76,9.83,10.92,13.67] {click(t,1+0.15*sin(t*4.7))}
for i in 0..<7{
    let s=Double(i)
    play(0.042+0.125*s,0.09,0.3*sin(s)){t in 0.067*(sin(pi2*t*(750+71*s))+0.5*noise())*exp(-58*t)}
}
for t in [2.65,4.4,8.12,11.43,14.02] {sweep(t,0.29,0.064)}
for at in [6.71,6.798] {
    var lp=0.0
    play(at,0.18){t in
        let w=noise()
        lp += 0.29*(w-lp)
        return ((w-lp)*0.29+sin(1960*t)*0.102)*exp(-t*54)
    }
}
// Short cross-channel reflections and a controlled release.
for lag in [3251,4729,7033] {
    for i in lag..<n {
        l[i]+=0.076*r[i-lag]
        r[i]+=0.076*l[i-lag]
    }
}
var stereo = [Float]()
for i in 0..<n {
    let fade=min(1,Double(i)/420)*min(1,Double(n-1-i)/41000)
    stereo.append(Float(tanh(l[i]*1.62)*fade))
    stereo.append(Float(tanh(r[i]*1.62)*fade))
}
try stereo.withUnsafeBytes {try Data($0).write(to: URL(fileURLWithPath:"build/send-shot/sound.f32"))}
