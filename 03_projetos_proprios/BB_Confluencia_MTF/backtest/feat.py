import pandas as pd, numpy as np
exec(open('btb.py').read().split("COST=")[0])
m1.index=pd.to_datetime(m1.index)
mi=m1.index.values; MH,ML,MC=m1.high.values,m1.low.values,m1.close.values
tol=(U-D)*0.10
nU=(H[:,None]>=U-tol).all(1); nL=(L[:,None]<=D+tol).all(1)
ok=~np.isnan(U).any(1)&~np.isnan(D).any(1)&~np.isnan(atr)
sig=np.where(nL&~nU&ok,1,np.where(nU&~nL&ok,-1,0))
idx=np.where(sig!=0)[0]; idx=idx[idx<len(C)-2]
def outcome(i,d,sl,tp,maxh=1440):
    k=np.searchsorted(mi,m15.index.values[i+1]); en=O[i+1]; s=en-d*sl; t=en+d*tp
    for kk in range(k,min(k+maxh,len(mi))):
        if (ML[kk]<=s if d==1 else MH[kk]>=s): return -sl, kk
        if (MH[kk]>=t if d==1 else ML[kk]<=t): return tp, kk
    return d*(MC[kk]-en), kk
rows=[]
h1w=(A60[:,0]-A60[:,2]); h1mid=pd.Series(A60[:,1])
slope=(h1mid-h1mid.shift(16)).values/np.where(h1w>0,h1w,np.nan)   # inclinacao media H1 (4h) / largura
bw_rank=pd.Series(h1w/ C).rolling(2000,min_periods=200).rank(pct=True).values
for i in idx:
    d=sig[i]
    for mode,dd in (('fade',d),('follow',-d)):
        for sl,tp in ((11,13),(11,22),(6,12)):
            r,kk=outcome(i,dd,sl,tp); rows.append(dict(i=i,t=m15.index[i],mode=mode,sl=sl,tp=tp,dir=dd,usd=r-0.40,exit=kk,
              hour=m15.index[i].hour,slope=slope[i]*d,bw=bw_rank[i],
              rej=(C[i]<U[i,0]) if d==-1 else (C[i]>D[i,0])))
pd.DataFrame(rows).to_pickle('sig.pkl'); print(len(idx))
