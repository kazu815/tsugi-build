import numpy as np, subprocess, sys
from scene import *
P=np.load('ref.npy'); cor=[P[33][:2],P[263][:2]]; mids=(P[468]+P[473])[:2]/2
B='/home/claude/tsugi-folders'; M=[f'{B}/ios/Web/third/face/{n}.tflite' for n in('detector','landmarks')]
cases=[((0,0,400),0),((0,100,450),90),((0,100,450),-90),((250,120,350),80),((-300,150,300),-75),((-350,200,300),100),((100,250,400),45),((0,0,700),90),((400,200,450),-95),((300,-100,300),20),((-450,50,350),85),((0,120,350),180)]
args=[];truth=[]
for i,(e,r) in enumerate(cases):
    im,line=scene(e,r,cor); b=np.dstack([im[...,::-1],np.full(im.shape[:2],255,'u1')]); f=f'/tmp/s{i}.bgra'; b.tofile(f); args+=[f,'1440','1080']; truth.append((e,line,r))
    if i in(1,5): 
        from PIL import Image; Image.fromarray(im).resize((480,360)).save(f'/tmp/s{i}.png')
o=subprocess.run([f'{B}/shield/target/release/examples/faces',*M,'110',*args],capture_output=True,text=True); print(o.stderr)
for l,(e,line,r) in zip(o.stdout.splitlines(),truth):
    q=l.split()
    if q[2]=='none': print(e,r,'NOT FOUND',q); continue
    x=np.array(list(map(float,q[2:8]))); e=np.array(e); print(e,r,'seen',q[1],'eye off mm',np.round(x[:3]-e,0),'angle off',round(np.degrees(np.arccos(np.clip(x[:3]@e/np.linalg.norm(x[:3])/np.linalg.norm(e),-1,1))),1),'line off',round(np.degrees(np.arccos(np.clip(x[3:]@line,-1,1))),1),'open/mouth',q[8:12],q[-1],'ms')
