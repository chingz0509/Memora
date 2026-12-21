import Foundation

// Original keyboard and pointer score for the prompt demo. Stereo 48kHz floating-point mix.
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
func kick(_ at:Double){
    play(at,0.39){t in
        let pitch=pi2*(53*t+2.0*(1-exp(-44*t)))
        return sin(pitch)*exp(-11*t)*0.36+noise()*exp(-430*t)*0.043
    }
}
func hat(_ at:Double,_ amp:Double,_ len:Double,_ pan:Double){
    var last=0.0
    play(at,len,pan){t in
        let v=noise();defer{last=v}
        return amp*(v-last)*exp(-6*t/len)
    }
}
func rim(_ at:Double) {
    for d in [0.0,0.009,0.018] {
        var v=0.0
        play(at+d,0.144,0.15){t in
            v=0.48*v+noise()*0.52
            return v*0.154*exp(-48*t)
        }
    }
    play(at,0.12){t in 0.092*sin(1550*t)*exp(-35*t)}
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
let bed = [[38,54,57,61,64],[40,56,59,62,66],[37,52,56,59,64],[42,57,61,64,68],
           [38,54,57,61,64],[40,56,59,62,66],[40,54,57,59,62],[33,52,57,61,64]]
for (bar,chord) in bed.enumerated(){
    let at = Double(bar)*2.0
    for j in 1...4 {
        keys(at+Double(j-1)*0.048,chord[j],0.061,Double(j-2)*0.25,bar==7 ? 2.89:1.96)
    }
    low(at,chord[0],bar==7 ? 1.96:1.03)
    if bar<7 {
        low(at+1.25,chord[0]+12,0.46)
        for j in 0...3 {hat(at+0.27+Double(j)*0.5,0.011,0.10,0.23)}
    }
}
for (at,key) in [(0.02,76),(0.31,81),(0.73,80),(1.25,76),(2.85,71),(4.1,73),(5.35,76),(7.02,80),(8.55,69),(9.45,73),(10.35,76),(11.96,83),(14.02,81),(14.13,85),(14.26,88),(15.3,81)] {
    pluck(at,key,0.10,sin(at*0.74)*0.30)
}
for t in [2.85,4.1,5.35,6.96,8.55,9.45,10.35,11.95,13.23,14.02] {
    click(t,1+0.095*sin(t*7))
}
for t in [1.86,6.21,7.23,12.36,14.08]{sweep(t,0.32,0.085)}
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
try stereo.withUnsafeBytes {try Data($0).write(to: URL(fileURLWithPath:"build/prompt-flow/sound.f32"))}
