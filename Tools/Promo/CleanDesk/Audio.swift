import Foundation

// Original keyboard and pointer score for the clean desktop demo. Stereo 48kHz floating-point mix.
let hz = 48000, n = 20 * hz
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
// A short electric piano waltz over a muted bass, with keyboard and shutter cues.
let chords=[[38,57,60,65,69],[43,55,59,62,69],[36,55,59,64,67],[41,57,60,64,67],
            [38,57,60,65,69],[43,55,59,62,69],[40,55,59,62,67],[45,55,60,64,71],
            [43,53,59,62,69],[36,55,59,64,67]]
for (i,chord) in chords.enumerated(){
    let time=2*Double(i)
    low(time,chord[0],1.66)
    for j in 1...4 {
        keys(time+0.034*Double(j),chord[j],0.077,(Double(j)-2.4)*0.37,2.15)
        if i%3 != 0 {keys(time+1.317+0.017*Double(j),chord[j],0.033,0.25,0.69)}
    }
}
for (at,pitch) in [(0.04,77),(0.53,81),(1.04,76),(1.63,74),(2.92,74),(3.52,79),(4.21,77),(5.34,76),(5.78,72),(6.39,76),(7.28,79),(8.53,81),(9.58,77),(9.89,81),(10.62,79),(11.65,74),(12.38,76),(13.24,79),(14.95,83),(15.24,81),(16.69,74),(17.72,79),(18.07,76),(18.45,79),(18.77,84)]{
    pluck(at,pitch,0.089,cos(at)*0.38)
}
for i in 0..<12{
    let t=0.29+0.085*Double(i)
    play(t,0.05,Double(i%4)*0.36-0.54){s in
        (sin(pi2*s*(664+Double(i)*37))+noise())*exp(-81*s)*0.039
    }
}
for t in [3.54,4.01,8.56,9.6,9.9,12.26,14.97,16.69,17.67]{click(t,1+0.15*cos(t*6.3))}
for t in [2.91,5.87,8.39,12.53,15.93]{sweep(t,0.37,0.064)}
for time in [5.22,5.31] {
    var lowPass=0.0
    play(time,0.15){t in
        let v=noise()
        lowPass+=0.33*(v-lowPass)
        return ((v-lowPass)*0.29+0.11*sin(2000*t))*exp(-t*57)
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
try stereo.withUnsafeBytes {try Data($0).write(to: URL(fileURLWithPath:"build/clean-desk/sound.f32"))}
