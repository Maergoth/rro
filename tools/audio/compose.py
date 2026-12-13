"""Render the original Career score and foley. Python 3, numpy and soundfile."""
from pathlib import Path
import numpy as np
import soundfile as sf

OUT = Path(__file__).resolve().parents[2]/"apps"/"client-godot"/"assets"/"sound"
OUT.mkdir(exist_ok=True, parents=True)
SR = 32000
rng = np.random.default_rng(4128)
tau = 2*np.pi

def tspan(seconds):
    return np.arange(round(seconds*SR))/SR

def envelope(t, attack=.006, release=.055):
    return (1-np.exp(-t/attack))*np.minimum(1, np.maximum(0,(t[-1]-t)/release))**2

def noise(t, width=1):
    n=rng.normal(size=len(t))
    return np.convolve(n, np.ones(width)/np.sqrt(width), mode="same")

def note(n, seconds, voice):
    t=tspan(seconds)
    w=tau*440*2**((n-69)/12)*t
    if voice=="keys": # tine piano, transient bell and a little detuning
        tone=.8*np.sin(w+.68*np.sin(2*w)*np.exp(-8*t))+.18*np.sin(w*1.0023)
        tone+=.18*np.sin(w*3.997)*np.exp(-7*t)
        return tone*np.exp(-1.8*t)*envelope(t,.006,.14)
    if voice=="vibes":
        return (np.sin(w)+.25*np.sin(w*4.015)*np.exp(-9*t)+.11*np.sin(w*9)*np.exp(-14*t))*np.exp(-2.2*t)*envelope(t,.003,.14)*(.92+.08*np.cos(28*t))
    if voice=="bass":
        w+=.12*(1-np.exp(-100*t))
        return (np.sin(w)+.55*np.sin(2*w)*np.exp(-3*t)+.31*np.sin(3*w)*np.exp(-6*t)+.17*noise(t,15)*np.exp(-65*t))*envelope(t,.009,.06)*np.exp(-2.6*t)
    if voice=="guitar":
        return sum(np.sin(k*w+.05*k*np.sin(t*22))*np.exp(-(4+1.8*k)*t)/k**.88 for k in range(1,8))*envelope(t,.002,.085)
    if voice=="reed":
        w+=.36*np.sin(t*30)*(1-np.exp(-3*t))
        return (np.sin(w)+.26*np.sin(3*w)+.08*np.sin(5*w)+.024*noise(t,3))*envelope(t,.034,.11)*np.exp(-1.45*t)
    if voice=="kick":return np.sin(tau*(51*t+1.32*(1-np.exp(-50*t))))*np.exp(-16*t)*envelope(t,.0015)
    if voice=="rim":return (.6*np.sin(tau*540*t)+.45*np.sin(tau*1150*t)+noise(t,2))*np.exp(-61*t)*envelope(t,.0004)
    if voice=="brush":return (noise(t,3)-noise(t,8)*.24)*np.exp(-11*t)*envelope(t,.009)
    return np.diff(noise(t),prepend=0)*np.exp(-30*t)*envelope(t,.001)

def write(name, samples, peak=.77):
    a=samples*peak/max(.001, np.abs(samples).max())
    with sf.SoundFile(OUT/(name+".ogg"), "w", SR, 1 if a.ndim==1 else 2,
                      subtype="VORBIS", compression_level=.36) as stream:
        for offset in range(0,len(a),4096):
            stream.write(a[offset:offset+4096])
    data,rate=sf.read(OUT/(name+".ogg"))
    assert len(a)==len(data) and rate==SR and np.abs(data).max()<1 and np.std(data)>.004, name
    print("%-12s %6.2fs  %5.1f dB RMS"%(name,len(data)/SR,20*np.log10(np.std(data))))

# Compact lead sheets. Bass root, four close-voiced chord tones, lead pitches.
A=[(38,[54,57,61,64],[73,76,78,76,73]), (47,[57,60,63,67],[75,72,71,69]),
   (40,[55,59,62,66],[67,71,74,78]),(45,[55,59,61,66],[76,73,71,69]),
   (42,[57,61,64,68],[69,73,76,80]),(47,[57,60,63,66],[78,75,72]),
   (40,[55,59,62,66],[71,74,78,81,78]),(45,[55,58,61,64],[76,73,70,69])]
B=[(43,[54,59,62,69],[74,78,81,78]),(42,[54,58,62,64],[76,74,70]),
   (47,[54,57,61,62],[71,73,74,78]),(38,[54,57,60,64],[76,72,69]),
   (43,[54,57,59,62],[66,69,71,74]),(36,[52,58,62,66],[76,78,76,74]),
   (40,[55,59,62,66],[71,74,78,76,74]),(45,[55,59,61,66],[73,71,69])]
C=[(41,[57,60,64,67],[72,76,79,81]),(43,[58,62,65,69],[77,74,70]),
   (40,[55,59,62,65],[71,74,77,76]),(45,[55,58,61,64],[73,70,69]),
   (38,[53,57,60,64],[69,72,76,77,76]),(43,[53,57,59,64],[74,71,69,67]),
   (36,[52,55,59,62],[64,67,71,74]),(36,[52,58,62,67],[76,72,70])]
def score(name,bpm,form,swing,shift):
    beat=60/bpm
    length=round(SR*beat*32*4)
    mix=np.zeros((length,2))
    def add(pos,voice,pitch,dur,volume,pan):
        start=round((((bar*4+pos)*beat)+rng.normal(0,.005))*SR)%length
        sample=note(pitch+shift,dur*beat,voice)*volume*rng.uniform(.9,1.08)
        clip=sample[:,None]*np.sqrt([1-pan,1+pan])
        take=min(length-start,len(clip))
        mix[start:start+take]+=clip[:take]
        if take<len(clip):mix[:len(clip)-take]+=clip[take:]
    for bar,(root,chord,melody) in enumerate(sum(form, [])):
        section=bar//8
        final=bar%8==7
        gap=final and section==3
        rush=name=="service"
        calm=name=="blueprint"
        rhythm=([0,1+swing,3+swing],[swing,2,3+swing],[0,2+swing],[0,1+swing,2+swing])[bar%4]
        for j,pos in enumerate([0,2] if gap else rhythm):
            for k,n in enumerate(chord):
                add(pos+k*.017, "keys" if (not rush or j==0) else "guitar", n,1.9 if j==0 else .82,.118,-.31)
        following=form[((bar+1)//8)%4][(bar+1)%8][0]
        target=following-1 if following>=root else following+1
        for j,n in enumerate([root,root+7,root+12 if bar%2 else root+7,target]):
            if j%2 and (calm or gap or (section==0 and not rush)):continue
            add(j if j!=1 or rush else 1+swing,"bass",n,1.17 if j%2==0 else .55,.39 if j%2==0 else .27,0)
        if not gap:
            for i in range(4):
                add(i,"hat",1,.24,.022 if i%2 else .015,.48)
                if i%2 or rush:add(i+swing,"hat",1,.19,.017,.42)
                if i%2==0:add(i,"kick",1,.6,.2 if rush else .13,0)
                if i%2:add(i,"brush",1,.6,.052,-.36)
                if (rush or section==2) and i==1:add(i,"rim",1,.32,.074,-.16)
            if bar%4==3:
                add(3+swing,"rim",1,.25,.049,-.18)
        phrase=([0,swing,1+swing,2,3+swing],[swing,1+swing,2,3],[0,1,1+swing,2+swing,3],[0,1+swing,3,3+swing])[bar%4]
        if calm:phrase=[0,1+swing,3] if bar%2==0 else [1,2+swing]
        if section==1 and bar%2:phrase=[0,2+swing]
        if section==3 and bar%4==1:phrase=[1,2,2+swing,3+swing]
        for i,(pos,n) in enumerate(zip(phrase,melody)):
            if gap and pos>1.75:break
            voice=("guitar" if calm else "vibes") if section!=2 else ("keys" if calm else "reed")
            if rush and section==1:voice="guitar"
            dur=1.45 if i==len(phrase)-1 or i==len(melody)-1 else min(1.2,phrase[i+1]-pos+.24)
            add(pos,voice,n,dur,.19 if voice!="guitar" else .24,.29)
            if section==3 and i==0:add(pos,"guitar",n-12,.72,.14,.43)
    # Wrap the room tail over the loop boundary for a continuous downbeat.
    room=mix.copy()
    for delay,amount in ((.039,.09),(.073,.085),(.112,.044),(.218,.033),(.41,.019)):
        room+=np.roll(mix[:,::-1],int(delay*SR),axis=0)*amount
    write(name,np.tanh(room*1.22),.76)

score("awning",104,[A,A,B,A],.635,0)
score("blueprint",86,[C,C,A,C],.55,-2)
score("service",127,[B,A,C,A],.598,3)

def cue(name,secs,events,peak=.7):
    wave=np.zeros(round(secs*SR))
    for at,voice,pitch,dur,level in events:
        offset=round(at*SR)
        clip=note(pitch,dur,voice)[:len(wave)-offset]
        wave[offset:offset+len(clip)]+=clip*level
    write(name,wave,peak)
for key,notes,voice,step in [
    ("credit",[81,88,90],"vibes",.09),("complete",[62,66,69,76],"keys",.084),
    ("miss",[59,53],"keys",.124),("door",[81,78],"vibes",.16),("alert",[74,74],"vibes",.145),
    ("rank",[69,73,76,81,85],"vibes",.085)]:
    duration=.55
    cue(key,len(notes)*step+duration,[(i*step,voice,n,duration,.75) for i,n in enumerate(notes)])
for name,sec in {"chop":.145,"build":.28,"ceramic":.44,"glass":.51,"step":.16,"paper":.23,
                 "sponge":.34,"splash":.39,"sizzle":.86,"pour":1.68,"wrench":.25,"bin":.29}.items():
    t=tspan(sec)
    def ping(freq):return np.sin(tau*freq*t)
    if name in ("chop","build","step","bin","wrench"):
        freq={"chop":367,"build":170,"step":88,"bin":122,"wrench":821}[name]
        s=(ping(freq)+.64*ping(freq*1.56)+.86*noise(t,5))*np.exp(-(38 if name=="step" else 52)*t)
        s+=.38*noise(t,17)*np.exp(-22*t)
        if name in ("build","wrench","bin"):s+=.67*np.roll(s,int(.105*SR))
        if name=="step":s=noise(t,30)*np.exp(-26*t)+.28*ping(88)*np.exp(-37*t)
    elif name in ("ceramic","glass"):
        f=1186 if name=="ceramic" else 1711
        s=(ping(f)+.47*ping(f*1.63)+.31*ping(f*2.4))*np.exp(-13*t)+noise(t,4)*np.exp(-133*t)
        s+=.48*np.roll(s,round(.057*SR))
    elif name=="paper":s=noise(t,4)*np.sin(np.pi*t/sec)**2*(.62+.38*np.sin(68*t))
    elif name=="sponge":s=noise(t,13)*np.sin(2*np.pi*t/sec)**2+.25*noise(t,3)*np.sin(np.pi*t/sec)
    elif name=="sizzle":
        s=.25*np.diff(noise(t),prepend=0)*np.exp(-2.1*t)
        for _ in range(45):
            start=int(rng.random()**1.8*len(t))
            s[start:]+=noise(t[start:])*np.exp(-180*t[:len(t)-start])*.43
    else:
        s=noise(t,7)*.13+noise(t,39)*.14
        for _ in range(int(sec*90)):
            start=int(rng.random()*len(t))
            a=t[:len(t)-start]
            s[start:]+=np.sin(tau*(rng.uniform(360,1400)*a+6200*a*a))*np.exp(-90*a)*.34
        s*=np.sin(np.pi*t/sec)**.49
    write(name,s*envelope(t,.002,.06))

# Repeated menu actions should never play a melody over the score. Use a
# soft felt tap for choices and a short paper shuffle for navigation.
for name,sec in (("tap",.065),("select",.085),("page",.145),("back",.125)):
    t=tspan(sec)
    if name in ("tap","select"):
        s=noise(t,26 if name=="tap" else 18)*np.exp(-60*t)
        s+=.45*noise(t,5)*np.exp(-190*t)
        s*=envelope(t,.0007,.022)
    else:
        pos=t/sec
        if name=="back":pos=1-pos
        s=(.8*noise(t,20)+pos*noise(t,6))*pos*(1-pos)**2
    write(name,s,.56 if name=="tap" else .42)
