import pandas as pd, numpy as np, numba
m1=pd.read_csv('data/big.csv',parse_dates=['datetime']).set_index('datetime')
def rs(r): return m1.resample(r,label='left',closed='left').agg({'open':'first','high':'max','low':'min','close':'last'}).dropna()
def wma(x,n):
    w=np.arange(1,n+1); return pd.Series(x).rolling(n).apply(lambda v:(v*w).sum()/w.sum(),raw=True).values
@numba.njit
def run(O,H,L,C,hull,ema,atr,mode,tpR,runner,cost):
    n=len(C); E=np.empty(n,np.int64); P=np.empty(n); RR=np.empty(n); k=0
    inT=False; side=0; eb=0; en=0.; sl=0.; dist=0.; stop=0.; best=0.; tp=0.; real=0.; rem=1.; stage=0
    for i in range(25,n-1):
        # gerenciar trade no candle fechado i
        if inT and i>=eb:
            why=0; ex=0.
            if (side==1 and L[i]<=stop) or (side==-1 and H[i]>=stop): why=1; ex=stop
            else:
                if mode==0 and ((side==1 and H[i]>=tp) or (side==-1 and L[i]<=tp)): why=2; ex=tp
                elif mode==1:
                    t1=en+side*dist; t2=en+side*1.5*dist
                    if stage==0 and ((side==1 and H[i]>=t1) or (side==-1 and L[i]<=t1)): stage=1; real+=1/3; rem-=1/3
                    if stage==1 and ((side==1 and H[i]>=t2) or (side==-1 and L[i]<=t2)): stage=2; real+=1.5/3; rem-=1/3
                if why==0 and i-eb+1>=runner: why=3; ex=C[i]
            if why!=0:
                r=real+rem*side*(ex-en)/dist
                E[k]=eb; P[k]=r*dist-cost; RR[k]=r; k+=1; inT=False
            elif mode==2:
                best=max(best,H[i]) if side==1 else min(best,L[i])
                fav=side*(best-en); ns=stop
                if fav>=1.0*dist:
                    lock=max(0.3*dist,0.40*fav); be=en+side*lock
                    ns=max(ns,be) if side==1 else min(ns,be)
                if fav>=1.5*dist:
                    t=best-side*2.0*atr[i]; ns=max(ns,t) if side==1 else min(ns,t)
                if (side==1 and ns>stop) or (side==-1 and ns<stop): stop=ns
        # sinal no candle fechado i
        if i<240 or inT: continue
        h=hull[i]; o_=hull[i-1]; c=C[i]; a=atr[i]
        if np.isnan(h) or np.isnan(o_) or a<=0: continue
        body=(c-O[i])/max(1e-8,H[i]-L[i]); s=0
        if h>o_ and c>h and L[i]<h and c>ema[i] and body>0.15: s=1
        elif h<o_ and c<h and H[i]>h and c<ema[i] and body<-0.15: s=-1
        if s==0: continue
        st=min(L[i],h)-0.12*a if s==1 else max(H[i],h)+0.12*a
        risk=s*(O[i+1]-st)
        if not (risk>=0.12*a and risk<=3.0*a): continue
        inT=True; side=s; eb=i+1; en=O[i+1]; sl=st; dist=risk; stop=st; best=en; tp=en+s*tpR*dist; real=0.; rem=1.; stage=0
    return E[:k],P[:k],RR[:k]
pf=lambda v:v[v>0].sum()/max(1e-9,-v[v<0].sum())
for tf,mins in (('20min',20),('15min',15),('30min',30)):
    d=rs(tf); O,H,L,C=[d[c].values for c in 'open high low close'.split()]
    pc=np.r_[C[0],C[:-1]]; tr=np.maximum(H-L,np.maximum(abs(H-pc),abs(L-pc)))
    atr=pd.Series(tr).ewm(alpha=1/14,adjust=False).mean().values
    ema=pd.Series(C).ewm(alpha=2/56,adjust=False).mean().values
    hull=wma(2*wma(C,10)-wma(C,21),5)
    yr=d.index.year.values
    print(f'\n== {tf}')
    for mode,lab in ((2,'TRAILING (padrao do indicador)'),(0,'TP unico 1.5R'),(1,'tercos 1R/1.5R + runner')):
        for cost in (0.0,0.40):
            E,P,RR=run(O,H,L,C,hull,ema,atr,mode,1.5,5760//mins,cost); y=yr[E]
            x=pd.Series(P,index=d.index[E]); eq=x.cumsum(); ys=x.groupby(x.index.year).sum()
            print(f"  {lab:28s} custo {cost:.2f} | op/mes {len(P)/83:5.1f} acerto {(P>0).mean()*100:3.0f}% | PF 20-22 {pf(P[y<=2022]):.2f} 2023 {pf(P[y==2023]):.2f} 24-26 {pf(P[y>=2024]):.2f} | total ${P.sum():+7.0f} ({P.sum()*100:+.0f} pts) queda ${(eq.cummax()-eq).max():.0f} anos+ {(ys>0).sum()}/7")
