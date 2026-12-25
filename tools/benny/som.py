# Som da entrada do Benny (síntese). Saída: som2.wav -> ffmpeg -c:a libvorbis entrada.ogg
import numpy as np, wave
R=48000; D=8.0; N=int(R*D); t=np.arange(N)/R; rg=np.random.default_rng(9)
I=lambda x,y: np.interp(t,x,y)
def banda(f0,f1,sem):                      # ruído limitado em frequência
    F=np.fft.rfft(np.random.default_rng(sem).standard_normal(N)); f=np.fft.rfftfreq(N,1/R)
    F*=np.exp(-np.maximum(np.log2(np.maximum(f,1)/f1),0)**2*2-np.maximum(np.log2(f0/np.maximum(f,1)),0)**2*2)
    x=np.fft.irfft(F,N); return x/x.std()
def tom(f): return np.sin(2*np.pi*np.cumsum(np.broadcast_to(f,t.shape))/R)
corpo=I([.35,2.0,4.9,6.0,6.25],[0,1,1,.9,0])
desce=I([.35,1.9,4.9,6.2],[1.35,1,1,1.9])
def lado(s):
    e=lambda f,v: 1+v*np.sin(2*np.pi*f*t+s)
    x=.50*corpo*(tom(32*desce)+.7*tom(48.3*desce+s*.3)*e(.31,.3)+.35*tom(64.9*desce-s*.4)*e(.47,.4))
    x+=.20*corpo*banda(40,170,3)*e(.23,.4)
    x+=.085*corpo*banda(220,900,4+s)*e(.61,.5)                    # matéria girando
    x+=.028*corpo*banda(1800,5200,6+s)*e(.9,.6)
    x+=.055*I([.9,2.2,4.9,6.0,6.2],[0,1,1,1.8,0])*sum(tom(f*desce*(1+.0016*s*k)) for k,f in enumerate([146.8,220.2,277.4]))/3
    x+=.30*I([.2,.8,1.9],[0,1,0])*banda(60,420,8)*.5
    # passos: sola de couro na plataforma, com o primeiro ainda abafado do outro lado
    for T,v,ab in((2.32,.25,1),(3.22,.8,0),(3.97,1,0),(4.27,.45,0)):
        q=t-T; m=q>=0; q=np.maximum(q,0)
        x+=m*v*(.55*np.sin(2*np.pi*(92*q-60*q*q))*np.exp(-q*38)+(0 if ab else .16)*banda(900,3800,int(T*100))*np.exp(-q*95)+.10*banda(180,700,int(T*50))*np.exp(-q*42))
    q=t-6.2; m=q>=0; q=np.maximum(q,0)
    x+=m*(.95*np.sin(2*np.pi*(38*q+4*(1-np.exp(-q*9))))*np.exp(-q*3.2)+.16*banda(80,900,20)*np.exp(-q*9))
    y=x.copy()
    for d,g in((.0531+.004*s,.26),(.0973,.2),(.1511-.005*s,.16),(.231,.11)):
        k=int(R*d); y[k:]+=x[:-k]*g
    return y
x=np.stack([lado(1),lado(-1)],1); x=np.tanh(x/np.abs(x).max()*1.5)*.85; x[-R//2:]*=np.linspace(1,0,R//2)[:,None]
w=wave.open("som2.wav","wb"); w.setnchannels(2); w.setsampwidth(2); w.setframerate(R); w.writeframes((x*32767).astype("<i2").tobytes()); w.close()
