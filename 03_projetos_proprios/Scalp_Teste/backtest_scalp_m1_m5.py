import pandas as pd, numpy as np, numba, itertools
d=pd.read_csv('data/big.csv',parse_dates=['datetime'],index_col='datetime')
@numba.njit
def eng(sig,O,H,L,C,A,slk,tpk,hold,cost):
    n=len(C); out=np.zeros(n); k=0; ent=np.zeros(n,np.int64); i=0
    while i<n-2:
        dd=sig[i]
        if dd==0 or A[i]<=0: i+=1; continue
        e=i+1; en=O[e]; sl=en-dd*slk*A[i]; tp=en+dd*tpk*slk*A[i]; r=0.0; j=e; done=False
        while j<min(e+hold,n):
            if (dd==1 and L[j]<=sl) or (dd==-1 and H[j]>=sl): r=dd*(sl-en); done=True; break
            if (dd==1 and H[j]>=tp) or (dd==-1 and L[j]<=tp): r=dd*(tp-en); done=True; break
            j+=1
        if not done: j=min(j,n-1); r=dd*(C[j]-en)
        out[k]=r-cost; ent[k]=e; k+=1; i=j+1
    return out[:k],ent[:k]
pf=lambda v:v[v>0].sum()/max(1e-9,-v[v<0].sum())
for tf in ('1min','5min'):
    m=d.resample(tf).agg({'open':'first','high':'max','low':'min','close':'last'}).dropna()
    O,H,L,C=[m[c].values for c in ('open','high','low','close')]; yr=m.index.year.values
    pc=np.r_[C[0],C[:-1]]; tr=np.maximum(H-L,np.maximum(abs(H-pc),abs(L-pc)))
    A=pd.Series(tr).ewm(alpha=1/14).mean().values; cs=pd.Series(C)
    e200=cs.ewm(span=200).mean().values; e9=cs.ewm(span=9).mean().values; e21=cs.ewm(span=21).mean().values
    dl=cs.diff(); rsi=100-100/(1+dl.clip(lower=0).ewm(alpha=.5).mean()/(-dl.clip(upper=0)).ewm(alpha=.5).mean())
    rsi=rsi.values; mid=cs.rolling(20).mean().values; sd=cs.rolling(20).std().values
    hh=pd.Series(H).rolling(12).max().shift(1).values; ll=pd.Series(L).rolling(12).min().shift(1).values
    S={}
    s=np.zeros(len(C),np.int64); s[(rsi<10)&(C>e200)]=1; s[(rsi>90)&(C<e200)]=-1; S['RSI2 reversao+tend']=s
    s=np.zeros(len(C),np.int64); s[C<mid-2*sd]=1; s[C>mid+2*sd]=-1; S['BB fade']=s
    s=np.zeros(len(C),np.int64); x=np.sign(e9-e21); cr=np.r_[0,np.diff(x)]!=0; s[cr&(x>0)&(C>e200)]=1; s[cr&(x<0)&(C<e200)]=-1; S['EMA9x21+tend']=s
    s=np.zeros(len(C),np.int64); s[(C>hh)&(C>e200)]=1; s[(C<ll)&(C<e200)]=-1; S['Rompe 12 velas+tend']=s
    print(f'===== {tf} =====')
    for nm,sg in S.items():
      for cost in (0.40,0.20):
        res=[]
        for slk,tpk in itertools.product((0.5,1,1.5,2,3),(0.5,1,1.5,2,3)):
            P,E=eng(sg,O,H,L,C,A,slk,tpk,60,cost); res.append((P.sum(),pf(P),len(P)))
        pos=sum(r[0]>0 for r in res); b=max(res)
        print(f'{nm:22s} custo{cost:.2f}: {pos}/25 configs com lucro | melhor ${b[0]:+8.0f} PF {b[1]:.2f} ops {b[2]} | pior ${min(res)[0]:+9.0f}')
