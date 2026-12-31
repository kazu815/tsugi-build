import sys; exec(open('try.py').read().split("cases=[")[0])
rng=np.random.default_rng(int(sys.argv[1])); n=int(sys.argv[2]); dim=float(sys.argv[3]); noise=float(sys.argv[4]); far=float(sys.argv[5])
cases=[]
while len(cases)<n:
    a=rng.uniform(0,2*np.pi); t=np.radians(rng.uniform(0,58)); d=rng.uniform(260,far); e=(d*np.sin(t)*np.cos(a),d*np.sin(t)*np.sin(a),d*np.cos(t))
    if abs(e[0]/e[2])>1.25 or abs(e[1]/e[2])>.85: continue
    cases.append((e,rng.uniform(-115,115)))
from concurrent.futures import ProcessPoolExecutor
def one(i):
    e,r=cases[i]; im,line=scene(e,r,cor,noise=noise,dim=dim,rng=np.random.default_rng(i)); b=np.dstack([im[...,::-1],np.full(im.shape[:2],255,'u1')]); f=f'/tmp/m{sys.argv[1]}_{i}.bgra'; b.tofile(f)
    q=subprocess.run([f'{B}/shield/target/release/examples/faces',*M,'110',f,'1440','1080'],capture_output=True,text=True).stdout.split(); import os; os.remove(f)
    if q[2]=='none': return (e,r,None,None,q[1])
    x=np.array(list(map(float,q[2:8]))); ee=np.array(e); return (e,r,float(np.linalg.norm(x[:3]-ee)/np.linalg.norm(ee)),float(np.degrees(np.arccos(np.clip(x[3:]@-line,-1,1)))),q[1])
if __name__=='__main__':
    with ProcessPoolExecutor(4) as p: R=list(p.map(one,range(n)))
    ok=[r for r in R if r[2] is not None]; print('found',len(ok),'of',n,'| off by part of the distance: median',round(np.median([r[2] for r in ok]),3),'worst',round(max(r[2] for r in ok),3),'| line degrees: median',round(np.median([r[3] for r in ok]),1),'worst',round(max(r[3] for r in ok),1))
    for r in R:
        if r[2] is None or r[3]>12: print(np.round(r[0]),round(r[1]),r[2:])
