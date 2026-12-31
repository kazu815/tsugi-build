"""Pictures a 110 degree camera would take of a flat portrait at a known place, turned by a known angle."""
import numpy as np, sys, os
from skimage import data
A=data.astronaut().astype('f4')
# eye corners in the portrait, by hand from MediaPipe on the upright picture (filled in by ref.py)
def scene(eye,roll,corners,W=1440,H=1080,fov=110,noise=4,dim=1.0,rng=np.random.default_rng(0)):
    f=W/2/np.tan(np.radians(fov/2)); L,R=[np.array(c,'f4') for c in corners]; mm=88.9/np.linalg.norm(R-L); mid=(L+R)/2
    # portrait axes on the screen: u = from the person's left... the picture shows the face unmirrored: image right = screen left
    a=np.radians(roll); e0=(R-L)/np.linalg.norm(R-L); e1=np.array([-e0[1],e0[0]])
    ys,xs=np.mgrid[0:H,0:W].astype('f4'); s=np.zeros((H,W,3),'f4')
    N=2
    for i in range(N):
        for j in range(N):
            X=-(xs+(i+.5)/N-W/2)/f; Y=(ys+(j+.5)/N-H/2)/f   # direction, z=1; screen: x right
            # the plane faces the camera: its normal is the direction to the eye
            n=np.array(eye,'f4'); d=np.linalg.norm(n); n=n/d
            t=d/(X*n[0]+Y*n[1]+n[2]); t=np.where(t>0,t,1e9)
            P=np.stack([X*t-eye[0],Y*t-eye[1],t-eye[2]],-1)
            # right of the face as the picture has it: at roll 0 the picture's right is the screen's left (-x)
            r=np.array([-np.cos(a),np.sin(a)*1.0,0]); r=r-n*(r@n); r/=np.linalg.norm(r)
            dn=np.cross(r,n); dn=dn if dn @ np.array([np.sin(a),np.cos(a),0])>0 else -dn
            u=(P@r)/mm; v=(P@dn)/mm
            px=mid[0]+u*e0[0]+v*e1[0]; py=mid[1]+u*e0[1]+v*e1[1]
            inside=(px>=0)&(py>=0)&(px<511)&(py<511)&(np.abs(t)<1e8)
            pi=np.clip(px,0,510.99); pj=np.clip(py,0,510.99); x0=pi.astype(int); y0=pj.astype(int); fx=(pi-x0)[...,None]; fy=(pj-y0)[...,None]
            c=(A[y0,x0]*(1-fx)+A[y0,x0+1]*fx)*(1-fy)+(A[y0+1,x0]*(1-fx)+A[y0+1,x0+1]*fx)*fy
            bg=np.stack([70+20*np.sin(xs/60),65+20*np.sin(ys/45),60+0*xs],-1)
            s+=np.where(inside[...,None],c,bg)
    s=s/N/N*dim+rng.normal(0,noise,s.shape)
    line=-r   # from the left eye to the right one on the screen... image-left corner (33) to image-right (263) is r, on the screen that's r itself
    return np.clip(s,0,255).astype('u1'),r
