import Foundation

// Original keyboard and pointer score for the paste-back demo. Stereo 48kHz floating-point mix.
let hz = 48000, n = 18 * hz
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
// A quiet, syncopated electric piano, leaving the first two copy clicks exposed.
let chords=[[45,55,59,60,64],[38,54,57,60,64],[43,54,57,59,62],[40,55,59,62,66],
            [45,55,59,60,64],[38,54,57,60,64],[47,54,57,62,66],[40,56,59,62,67],[45,55,59,60,64]]
for (i,chord) in chords.enumerated(){
    let at=Double(i)*2.0
    let gain=i==0 ? 0.035 : 0.066
    for j in 1...4 {
        keys(at+0.025*Double(j),chord[j],gain,(Double(j)-2)*0.29,i==8 ? 2.4:1.68)
        if i>0 && i<8 {keys(at+1.27+0.012*Double(j),chord[j],0.038,0.15,0.63)}
    }
    if i>0 {low(at,chord[0],1.35)}
    if [2,4,5,6].contains(i){low(at+1.49,chord[0]+12,0.48)}
}
for (t,k) in [(0.19,76),(1.03,79),(2.66,74),(3.06,71),(4.98,78),(5.33,81),(5.72,83),(6.7,71),(6.87,74),(7.05,78),(8.25,76),(9.26,72),(10.24,69),(11.25,72),(12.06,74),(12.77,78),(13.52,81),(14.21,79),(15.47,76),(16.06,72),(16.33,76),(16.54,79),(16.82,83)] {
    pluck(t,k,0.102,sin(t*0.76)*0.43)
}
for t in [0.24,1.09,2.67,3.91,4.97,6.81,8.85,9.05,9.26,11.29,12.05,14.21,15.42] {click(t,1+0.18*sin(t*4))}
for t in [2.04,4.22,6.63,8.84,10.01,12.2,14.65] {sweep(t,0.28,0.066)}
for i in 0..<6 {
    let v=Double(i)
    play(6.92+0.175*v,0.06,-0.35+0.11*v){t in
        0.057*(sin(pi2*t*(560+v*85))+noise()*0.66)*exp(-85*t)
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
try stereo.withUnsafeBytes {try Data($0).write(to: URL(fileURLWithPath:"build/paste-back/sound.f32"))}
