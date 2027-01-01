# Made-up sounds for the tests: a song of 90 s, talk, a jingle of 3 s, music to talk over.
import numpy as np, subprocess, sys
R=22050; rng=np.random.default_rng(5)
def tone(f,n,a=0.02): t=np.arange(n)/R; e=np.minimum(1,t/a)*np.exp(-t*2.2); return sum(np.sin(2*np.pi*f*h*t)/h**1.3 for h in range(1,6))*e
def song(sec,seed,bpm=132):
    g=np.random.default_rng(seed); out=np.zeros(int(sec*R)+R*2); b=60/bpm; scale=[0,2,4,5,7,9,11]; root=g.choice([220,233,247,262])
    for bar in range(int(sec/(4*b))+1):
        c=g.integers(0,7); 
        for k in range(3): f=root/2*2**(scale[(c+2*k)%7]/12); i=int(bar*4*b*R); s=tone(f,int(3.6*b*R)); out[i:i+len(s)]+=0.5*s[:max(0,len(out)-i)]
        for q in range(8):
            if g.random()<.8: f=root*2*2**(scale[g.integers(0,7)]/12); i=int((bar*4+q/2)*b*R); s=tone(f,int(b*.6*R)); e=min(len(s),max(0,len(out)-i)); out[i:i+e]+=s[:e]*.8
        for q in range(4): i=int((bar*4+q)*b*R); n=g.normal(size=int(.09*R))*np.exp(-np.arange(int(.09*R))/R*40); e=min(len(n),max(0,len(out)-i)); out[i:i+e]+=n[:e]*.7
    out=out[:int(sec*R)]; return out/np.abs(out).max()*.6
def talk(sec,seed):
    # Syllables of a voice: a pitch that wanders, three formants, pauses; some room noise.
    g=np.random.default_rng(seed); out=g.normal(size=int(sec*R))*.004; i=0
    while i<len(out)-R:
        if g.random()<.12: i+=int(g.uniform(.3,1.4)*R); continue
        n=int(g.uniform(.09,.26)*R); t=np.arange(n)/R; f0=g.uniform(95,260)*(1+.1*np.sin(t*g.uniform(4,9))); ph=2*np.pi*np.cumsum(f0)/R; F=[g.uniform(300,900),g.uniform(900,2300),g.uniform(2300,3200)]
        s=sum(np.sin(h*ph)*sum(np.exp(-((h*170-f)/160)**2)/(k+1) for k,f in enumerate(F)) for h in range(1,19)); s=s*np.hanning(n); out[i:i+n]+=s/(np.abs(s).max()+1e-9)*g.uniform(.2,.5); i+=n+int(g.uniform(.01,.06)*R)
    return out
def save(name,x,kb=48): subprocess.run(["ffmpeg","-y","-loglevel","error","-f","f32le","-ar",str(R),"-ac","1","-i","-","-c:a","aac","-b:a",f"{kb}k","-movflags","empty_moov+default_base_moof+frag_keyframe","-frag_duration","5000000",name],input=x.astype("f4").tobytes(),check=True)
L=int(12*60*R)
def put(x,y,at,g=1): i=int(at*R); x[i:i+len(y)]+=g*y[:len(x)-i]
op,ed=song(89.5,1),song(90,2,104); jingle=song(3.2,3,150); bgm=song(240,4,96); short=song(35,9)
def episode(seed,at,tail):
    x=talk(720,seed); a=int(at*R); x[a:a+len(op)]*=.0; put(x,op,at); b=int((720-tail)*R); x[b:b+len(ed)]*=0; put(x,ed,720-tail)
    for k in range(6): put(x,song(20,seed*50+k,90),g.uniform(150,500) if (g:=np.random.default_rng(seed*9+k)) else 0,.15)
    return x
save("ep1.mp4",episode(11,48.3,118.2)); save("ep2.mp4",episode(12,0.0,92.6)); save("ep3.mp4",episode(13,121.77,131.9))
for n in (1,2,3):
    x=talk(720,20+n); 
    for at in (20+n*3,200+n*11,650): put(x,jingle,at)
    save(f"jingle{n}.mp4",x)
    x=talk(720,30+n); put(x,bgm,10+n*4,.12); put(x,bgm,10+n*4+240,.12); put(x,bgm,10+n*4+480,.12); save(f"bgm{n}.mp4",x)
    x=talk(720,40+n); put(x,short,30+n*7); save(f"short{n}.mp4",x)
