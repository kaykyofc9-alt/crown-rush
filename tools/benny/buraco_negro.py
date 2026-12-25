# Trajetória da luz em volta de um buraco negro de Schwarzschild (Rs = 1): para cada ponto da
# imagem, onde o raio cruza o disco (até 2 vezes), se cai no buraco e onde sai atrás.
import sys, numpy as np
T=sys.argv[1]   # pasta temporária; depois rode tools/benny/empacotar.gd com a mesma pasta
N=512; W=10.0; D=34.0; EL=np.radians(13.0); RO=np.radians(-7.0)
g=(np.arange(N)+.5)/N*2-1
X,Y=np.meshgrid(g*W,-g*W); X=X.ravel();Y=Y.ravel()
p=np.stack([0*X,0*X,0*X+D],1); d=np.stack([X,Y,0*X-D],1); d/=np.linalg.norm(d,axis=1)[:,None]
n=np.array([np.sin(RO)*np.cos(EL),np.cos(RO)*np.cos(EL),np.sin(EL)])
e1=np.array([np.cos(RO),-np.sin(RO),0.]); e2=np.cross(n,e1)
h2=(np.cross(p,d)**2).sum(1)
M=len(X); hit=np.full((M,2,2),np.nan); k=np.zeros(M,int); cap=np.zeros(M,bool); bg=np.full((M,2),np.nan); viva=np.ones(M,bool)
def ac(p): r2=(p*p).sum(1); return -1.5*h2a[:,None]*p/(r2**2.5)[:,None]
idx=np.arange(M); h2a=h2
for it in range(900):
    r=np.linalg.norm(p,axis=1); dt=np.clip(r*.045,.012,.9)[:,None]
    a=ac(p); v=d+a*dt*.5; q=p+v*dt; a2=ac(q); nd=v+a2*dt*.5
    s0=p@n; s1=q@n; c=np.where((s0*s1<0))[0]
    if len(c):
        f=(s0[c]/(s0[c]-s1[c]))[:,None]; x=p[c]+(q[c]-p[c])*f; rr=np.linalg.norm(x,axis=1); ok=(rr>1.6)&(rr<13)&(k[idx[c]]<2)
        c=c[ok]; x=x[ok]; j=idx[c]; hit[j,k[j],0]=x@e1; hit[j,k[j],1]=x@e2; k[j]+=1
    zc=np.where((p[:,2]>-13)&(q[:,2]<=-13))[0]
    if len(zc): f=((p[zc,2]+13)/(p[zc,2]-q[zc,2]))[:,None]; x=p[zc]+(q[zc]-p[zc])*f; bg[idx[zc]]=x[:,:2]
    p,d=q,nd; r=np.linalg.norm(p,axis=1); caiu=r<1.02; cap[idx[caiu]]=True
    fica=~caiu&~((r>40)&((p*d).sum(1)>0))&~(p[:,2]<-14)
    p,d,idx,h2a=p[fica],d[fica],idx[fica],h2a[fica]
    if len(p)==0: break
print("passos",it,"raio da sombra",np.sqrt(cap.sum()/np.pi)*2*W/N, "presos",len(p))
cap[idx]=True
R=np.hypot(X,Y); off=bg-np.stack([X,Y],1)*(D+13)/D          # sem buraco o raio sairia aqui
off=off*D/(D+13)
def tapa(a):                                                    # estende para os vizinhos sem valor
    a=a.reshape(N,N,-1).copy()
    for _ in range(60):
        m=np.isnan(a[...,0])
        if not m.any(): break
        for dy,dx in((0,1),(1,0),(0,-1),(-1,0)):
            b=np.roll(a,(dy,dx),(0,1)); m=np.isnan(a[...,0]); a[m]=b[m]
    return np.nan_to_num(a)
m1=(~np.isnan(hit[:,0,0])).reshape(N,N).astype(float); m2=(~np.isnan(hit[:,1,0])).reshape(N,N).astype(float)
off=np.clip(off,-14,14)
A=np.concatenate([tapa(hit[:,0]),tapa(hit[:,1])],2); B=np.concatenate([m1[...,None],m2[...,None],tapa(off)],2)
# brilho médio do disco, bem desfocado: o clarão em volta
def I(uv,m): r=np.hypot(uv[...,0],uv[...,1]); return m*np.clip((r-2.5)/.8,0,1)*np.clip((8.2-r)/4,0,1)*(3/np.maximum(r,1))**2
b=I(A[...,:2],m1)+.8*I(A[...,2:],m2); F=np.fft.rfft2(np.pad(b,N//2)); fy=np.fft.fftfreq(2*N)[:,None]; fx=np.fft.rfftfreq(2*N)
gl=sum(w*np.fft.irfft2(F*np.exp(-2*(np.pi*s)**2*(fy**2+fx**2)))[N//2:-N//2,N//2:-N//2] for s,w in((7,.35),(24,.35),(70,.3)))
C=np.stack([cap.reshape(N,N).astype(float),gl/gl.max()],2)
for nome,t in(("a",A),("b",B),("c",C)): t.astype("<f2").tofile(f"{T}/bn_{nome}.bin")
# matéria do disco: ruído em várias escalas, periódico no ângulo e esticado na direção do giro
rg=np.random.default_rng(5); H,L=512,1024; ky=np.fft.fftfreq(H)*H; kx=np.fft.rfftfreq(L)*L
def ru(ex,exp): kk=np.hypot(ky[:,None],kx*ex)+1; f=np.fft.irfft2(np.fft.rfft2(rg.standard_normal((H,L)))*kk**-exp); f=(f-f.mean())/f.std(); return np.clip(.5+f*.2,0,1)
from PIL import Image
Image.fromarray((np.stack([ru(5,1.35),ru(11,1.05),ru(2.2,1.7)],2)*255).astype("u1")).save(f"{T}/bn_ruido.png")
