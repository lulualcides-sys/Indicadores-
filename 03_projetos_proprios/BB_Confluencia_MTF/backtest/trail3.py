import pandas as pd, numpy as np
exec(open('feat.py').read().split("rows=[]")[0])
h1mid=pd.Series(A60[:,1]); slope=(h1mid-h1mid.shift(16)).values
rejU=C<U[:,0]; rejL=C>D[:,0]
BUY =(sig==-1)&rejU&(slope>0)     # tocou banda SUPERIOR das 3 -> COMPRA (rompimento)
SELL=(sig==1)&rejL&(slope<0)      # tocou banda INFERIOR das 3 -> VENDA
def seq(sl,tp,cost=0.40):
    out=[];i=0;n=len(C)-2
    while i<n:
        d=1 if BUY[i] else (-1 if SELL[i] else 0)
        if not d: i+=1; continue
        r,kk=outcome(i,d,sl,tp); out.append((m15.index[i],d,r-cost))
        i=max(i+1,np.searchsorted(m15.index.values,mi[kk],side='right'))
    return pd.DataFrame(out,columns=['t','dir','usd'])
def outT(i,d,sl,tp,act,trl,maxh=1440):
    k=np.searchsorted(mi,m15.index.values[i+1]); en=O[i+1]; s=en-d*sl; t=en+d*tp if tp else None; best=en
    for kk in range(k,min(k+maxh,len(mi))):
        if (ML[kk]<=s if d==1 else MH[kk]>=s): return d*(s-en),kk
        if t is not None and (MH[kk]>=t if d==1 else ML[kk]<=t): return tp,kk
        best=max(best,MH[kk]) if d==1 else min(best,ML[kk])
        if act is not None and d*(best-en)>=act:
            ns=best-d*trl
            if (ns-s)*d>0: s=ns
    return d*(MC[kk]-en),kk
def seqT(sl,tp,act,trl):
    out=[];i=0;n2=len(C)-2
    while i<n2:
        d=1 if BUY[i] else (-1 if SELL[i] else 0)
        if not d: i+=1; continue
        r,kk=outT(i,d,sl,tp,act,trl); out.append((m15.index[i],r-0.40))
        i=max(i+1,np.searchsorted(m15.index.values,mi[kk],side='right'))
    return pd.DataFrame(out,columns=['t','usd'])
for lab,a in [('fixo SL1100 TP3300',(11,33,None,None)),('BE: ganhou 1100 -> stop na entrada, TP3300',(11,33,11,11)),
              ('ganhou 1100 -> stop 800 do topo, TP3300',(11,33,11,8)),('ganhou 1500 -> stop 1100 do topo, sem TP',(11,None,15,11)),
              ('ganhou 2200 -> stop 1100 do topo, sem TP',(11,None,22,11)),('ganhou 1100 -> stop 1100 do topo, sem TP',(11,None,11,11))]:
    t=seqT(*a); g=t.usd>0; eq=t.usd.cumsum(); dd=(eq.cummax()-eq).max(); pf=t.usd[g].sum()/-t.usd[~g].sum()
    y=t.groupby(t.t.dt.year).usd.sum().round(0)
    print(f"{lab:44s} {len(t)} op {g.mean()*100:.0f}% total {t.usd.sum():+.0f} PF {pf:.2f} queda {dd:.0f} anos+ {(y>0).sum()}/7 {list(y.astype(int))}")
