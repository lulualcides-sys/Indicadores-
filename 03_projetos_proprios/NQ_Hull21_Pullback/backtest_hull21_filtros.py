exec(open('hull.py').read().split("\npf=lambda")[0])
import numba
@numba.njit
def run2(O,H,L,C,hull,ema,atr,ok,mode,tpR,runner,cost,rmin):
    n=len(C); E=np.empty(n,np.int64); P=np.empty(n); k=0
    inT=False; side=0; eb=0; en=0.; dist=0.; stop=0.; best=0.; tp=0.
    for i in range(25,n-1):
        if inT and i>=eb:
            why=0; ex=0.
            if (side==1 and L[i]<=stop) or (side==-1 and H[i]>=stop): why=1; ex=stop
            elif mode==0 and ((side==1 and H[i]>=tp) or (side==-1 and L[i]<=tp)): why=2; ex=tp
            elif i-eb+1>=runner: why=3; ex=C[i]
            if why!=0:
                E[k]=eb; P[k]=side*(ex-en)-cost; k+=1; inT=False
            elif mode==2:
                best=max(best,H[i]) if side==1 else min(best,L[i])
                fav=side*(best-en); ns=stop
                if fav>=dist:
                    be=en+side*max(0.3*dist,0.4*fav); ns=max(ns,be) if side==1 else min(ns,be)
                if fav>=1.5*dist:
                    t=best-side*2.0*atr[i]; ns=max(ns,t) if side==1 else min(ns,t)
                if (side==1 and ns>stop) or (side==-1 and ns<stop): stop=ns
        if i<240 or inT: continue
        h=hull[i]; o_=hull[i-1]; c=C[i]; a=atr[i]
        if np.isnan(h) or np.isnan(o_) or a<=0: continue
        body=(c-O[i])/max(1e-8,H[i]-L[i]); s=0
        if h>o_ and c>h and L[i]<h and c>ema[i] and body>0.15: s=1
        elif h<o_ and c<h and H[i]>h and c<ema[i] and body<-0.15: s=-1
        if s==0 or ok[i]*s<=0 and ok[i]!=2: continue
        st=min(L[i],h)-0.12*a if s==1 else max(H[i],h)+0.12*a
        risk=s*(O[i+1]-st)
        if not (risk>=rmin and risk>=0.12*a and risk<=3.0*a): continue
        inT=True; side=s; eb=i+1; en=O[i+1]; dist=risk; stop=st; best=en; tp=en+s*tpR*dist
    return E[:k],P[:k]
pf=lambda v:v[v>0].sum()/max(1e-9,-v[v<0].sum())
d=rs('20min'); O,H,L,C=[d[c].values for c in 'open high low close'.split()]
pc=np.r_[C[0],C[:-1]]; tr=np.maximum(H-L,np.maximum(abs(H-pc),abs(L-pc)))
atr=pd.Series(tr).ewm(alpha=1/14,adjust=False).mean().values
ema=pd.Series(C).ewm(alpha=2/56,adjust=False).mean().values
hull=wma(2*wma(C,10)-wma(C,21),5); T=d.index; yr=T.year.values; hr=T.hour.values
h4=m1.resample('240min').agg({'close':'last'}).dropna(); e50=h4.close.ewm(span=50,adjust=False).mean(); e200=h4.close.ewm(span=200,adjust=False).mean()
h4t=np.sign(e50-e200); h4t.index=h4t.index+pd.Timedelta('4h'); h4T=h4t.reindex(T+pd.Timedelta('20min'),method='ffill').values
h1=m1.resample('60min').agg({'close':'last'}).dropna(); mid=h1.close.rolling(20).mean(); h1t=np.sign(h1.close-mid); h1t.index=h1t.index+pd.Timedelta('1h'); h1T=h1t.reindex(T+pd.Timedelta('20min'),method='ffill').values
atrk=pd.Series(atr).rolling(3000,min_periods=300).rank(pct=True).values
body=(C-O)/np.maximum(H-L,1e-9)
TWO=np.full(len(C),2.0)
for rmin in (0.0,3.0,5.0,8.0,11.0):
  for lab,ok in (('sem filtro',TWO),('H4 a favor',h4T),('vol alta',np.where(atrk>0.5,2,0))):
    ok=np.nan_to_num(ok).astype(np.float64)
    E,P=run2(O,H,L,C,hull,ema,atr,ok,2,1.5,288,0.40,rmin); y=yr[E]
    x=pd.Series(P,index=T[E]); eq=x.cumsum(); ys=x.groupby(x.index.year).sum()
    print(f"  stop min {int(rmin*100):5d} pts | {lab:11s} op/mes {len(P)/83:5.1f} acerto {(P>0).mean()*100:3.0f}% | PF 20-22 {pf(P[y<=2022]):.2f} 2023 {pf(P[y==2023]):.2f} 24-26 {pf(P[y>=2024]):.2f} | ~${P.sum()/6.9:+.0f}/ano queda ${(eq.cummax()-eq).max():.0f} anos+ {(ys>0).sum()}/7")
