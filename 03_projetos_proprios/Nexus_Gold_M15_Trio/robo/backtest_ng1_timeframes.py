import pandas as pd, numpy as np
from numba import njit
d=pd.read_csv('data/big.csv',parse_dates=['datetime'],index_col='datetime')
agg={'open':'first','high':'max','low':'min','close':'last'}
def bars(tf): return d.resample(tf).agg(agg).dropna()
H4=bars('4h'); e50=H4.close.ewm(span=50,adjust=False).mean(); e200=H4.close.ewm(span=200,adjust=False).mean()
h4s=np.sign(e50-e200); h4s.index=h4s.index+pd.Timedelta('4h')   # so vale depois de fechar
def bands(tf):
    b=bars(tf); m=b.close.rolling(20).mean(); s=b.close.rolling(20).std(ddof=0)
    x=pd.DataFrame({'u':m+2*s,'m':m,'l':m-2*s}); x.index=x.index+pd.Timedelta(tf); return x  # disponivel no fechamento
@njit
def eng(sig,O,H,L,C,sl,a1,mv,hold,cost):
    n=len(C); P=np.zeros(n); E=np.zeros(n,np.int64); k=0; i=0
    while i<n-2:
        dd=sig[i]
        if dd==0: i+=1; continue
        e=i+1; en=O[e]; st=en-dd*sl; best=en; j=e; r=0.0; done=False
        while j<min(e+hold,n):
            if (dd>0 and L[j]<=st) or (dd<0 and H[j]>=st): r=dd*(st-en); done=True; break
            best=max(best,H[j]) if dd>0 else min(best,L[j])
            if dd*(best-en)>=a1:
                ns=best-dd*mv
                ns=max(ns,en) if dd>0 else min(ns,en)
                st=max(st,ns) if dd>0 else min(st,ns)
            j+=1
        if not done: j=min(j,n-1); r=dd*(C[j]-en)
        P[k]=r-cost; E[k]=e; k+=1; i=j+1
    return P[:k],E[:k]
pf=lambda v:v[v>0].sum()/max(1e-9,-v[v<0].sum())
def run(base,mid,top,mins):
    B=bars(base); t_close=B.index+pd.Timedelta(base)
    def at(x,shift=pd.Timedelta(0)): return x.reindex(t_close-shift,method='ffill')
    b1,b2,b3=at(bands(base)),at(bands(mid)),at(bands(top)); b3o=at(bands(top),4*pd.Timedelta(top))
    tr=h4s.reindex(t_close,method='ffill').values
    H,L,C,O=B.high.values,B.low.values,B.close.values,B.open.values
    t=lambda b:(b.u.values-b.l.values)*0.10
    nU=(H>=b1.u.values-t(b1))&(H>=b2.u.values-t(b2))&(H>=b3.u.values-t(b3))
    nL=(L<=b1.l.values+t(b1))&(L<=b2.l.values+t(b2))&(L<=b3.l.values+t(b3))
    s=np.zeros(len(C),np.int64)
    s[nU&~nL&(C<b1.u.values)&(b3.m.values>b3o.m.values)&(tr==1)]=1
    s[nL&~nU&(C>b1.l.values)&(b3.m.values<b3o.m.values)&(tr==-1)]=-1
    k=mins/15; T=B.index; hold=int(192/k)
    for esc,lab in ((1.0,'pontos iguais ao M15'),(np.sqrt(k),'pontos ajustados ao tempo')):
        if mins==15 and esc!=1.0: continue
        P,E=eng(s,O,H,L,C,11*esc,22*esc,11*esc,hold,0.40)
        y=T[E].year; ys=pd.Series(P).groupby(y).sum(); eq=np.cumsum(P); q=(np.maximum.accumulate(eq)-eq).max()
        print(f'{base:>5s}+{mid}+{top} {lab:26s} SL {11*esc:4.1f}: ops/mes {len(P)/83:5.1f} PF {pf(P[y<=2022]):.2f}/{pf(P[y==2023]):.2f}/{pf(P[y>=2024]):.2f} lucro ${P.sum():+6.0f} queda ${q:4.0f} anos+ {(ys>0).sum()}/7')
run('5min','15min','30min',5)
run('15min','30min','1h',15)
run('30min','1h','2h',30)
run('1h','2h','4h',60)
run('4h','8h','1D',240)
