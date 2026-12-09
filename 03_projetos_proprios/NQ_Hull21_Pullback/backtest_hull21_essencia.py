exec(open('backtest_hull21_lateral.py').read().split("\nF={")[0])
import itertools
@numba.njit
def run3(O,H,L,C,hull,ema,atr,ok,beR,lockR,lockP,trS,trA,riskMax,cost):
    n=len(C); E=np.empty(n,np.int64); P=np.empty(n); k=0
    inT=False; side=0; eb=0; en=0.; dist=0.; stop=0.; best=0.
    for i in range(25,n-1):
        if inT and i>=eb:
            ex=0.; why=0
            if (side==1 and L[i]<=stop) or (side==-1 and H[i]>=stop): why=1; ex=stop
            elif i-eb+1>=288: why=3; ex=C[i]
            if why!=0:
                E[k]=eb; P[k]=side*(ex-en)-cost; k+=1; inT=False
            else:
                best=max(best,H[i]) if side==1 else min(best,L[i])
                fav=side*(best-en); ns=stop
                if fav>=beR*dist:
                    be=en+side*max(lockR*dist,lockP*fav); ns=max(ns,be) if side==1 else min(ns,be)
                if fav>=trS*dist:
                    t=best-side*trA*atr[i]; ns=max(ns,t) if side==1 else min(ns,t)
                if (side==1 and ns>stop) or (side==-1 and ns<stop): stop=ns
        if i<240 or inT: continue
        h=hull[i]; o_=hull[i-1]; c=C[i]; a=atr[i]
        if np.isnan(h) or np.isnan(o_) or a<=0: continue
        body=(c-O[i])/max(1e-8,H[i]-L[i]); s=0
        if h>o_ and c>h and L[i]<h and c>ema[i] and body>0.15: s=1
        elif h<o_ and c<h and H[i]>h and c<ema[i] and body<-0.15: s=-1
        if s==0 or (ok[i]*s<=0 and ok[i]!=2): continue
        st=min(L[i],h)-0.12*a if s==1 else max(H[i],h)+0.12*a
        risk=s*(O[i+1]-st)
        if not (risk>=0.12*a and risk<=riskMax*a): continue
        inT=True; side=s; eb=i+1; en=O[i+1]; dist=risk; stop=st; best=en
    return E[:k],P[:k]
res=[]
for ad in (0,25,30,35):
  for h4 in (0,1):
    ok=np.full(n,2.)
    if ad: ok=np.where(adx>=ad,2.,0.)
    if h4: ok=np.where(ok>0,np.nan_to_num(h4T),0.)
    ok=ok.astype(np.float64)
    for beR,lockP,trS,trA,rmax in itertools.product((0.7,1.0,1.5),(0.3,0.4,0.5),(1.5,2.0),(2.0,3.0),(3.0,)):
        E,P=run3(O,H,L,C,hull,ema,atr,ok,beR,0.3,lockP,trS,trA,rmax,0.40)
        if len(P)<60: continue
        y=yr[E]; x=pd.Series(P,index=T[E]); eq=x.cumsum(); ys=x.groupby(x.index.year).sum()
        m=min(pf(P[y<=2022]),pf(P[y==2023]),pf(P[y>=2024]))
        res.append((m,f"ADX>={ad:2d} H4{h4} trava apos {beR}R {int(lockP*100)}% | trail apos {trS}R {trA}ATR | op/mes {len(P)/83:4.1f} PF {pf(P[y<=2022]):.2f}/{pf(P[y==2023]):.2f}/{pf(P[y>=2024]):.2f} total ${P.sum():+5.0f} queda ${(eq.cummax()-eq).max():4.0f} anos+ {(ys>0).sum()}/7"))
res.sort(key=lambda r:-r[0])
for m,l in res[:14]: print(l)
print([l for m,l in res if 'ADX>= 0 H40 trava apos 1.0R 40% | trail apos 1.5R 2.0ATR' in l])
