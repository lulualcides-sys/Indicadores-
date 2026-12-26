import pandas as pd, numpy as np
d=pd.read_csv('data/big.csv',parse_dates=['datetime'],index_col='datetime')
D=d.resample('1D').agg({'open':'first','high':'max','low':'min','close':'last'}).dropna()
D=D[D.index.dayofweek<5]
O,H,L,C=[D[c].values for c in ('open','high','low','close')]; n=len(C); yr=D.index.year.values
pc=np.r_[C[0],C[:-1]]; A=pd.Series(np.maximum(H-L,np.maximum(abs(H-pc),abs(L-pc)))).ewm(alpha=1/20).mean().values
pf=lambda v:v[v>0].sum()/max(1e-9,-v[v<0].sum())
def dd(p): eq=np.cumsum(p); return (np.maximum.accumulate(eq)-eq).max()
def run(sig_fn,stopk,lab,trail=True):
    P=[];Y=[];i=60
    while i<n-1:
        s=sig_fn(i)
        if s==0: i+=1; continue
        e=i+1; en=O[e]; st=en-s*stopk*A[i]; best=en; j=e
        while j<n:
            if (s>0 and L[j]<=st) or (s<0 and H[j]>=st): r=s*(st-en); break
            best=max(best,H[j]) if s>0 else min(best,L[j])
            if trail: ns=best-s*stopk*A[j]; st=max(st,ns) if s>0 else min(st,ns)
            j+=1
        else: r=s*(C[-1]-en); j=n-1
        P.append(r-0.4); Y.append(yr[e]); i=j+1
    P=np.array(P); Y=np.array(Y); ys=pd.Series(P).groupby(Y).sum()
    print(f'{lab:40s} ops {len(P):3d} acerto {(P>0).mean()*100:3.0f}% PF {pf(P):.2f} [{pf(P[Y<=2022]):.2f}/{pf(P[Y==2023]):.2f}/{pf(P[Y>=2024]):.2f}] lucro ${P.sum():+6.0f} queda ${dd(P):4.0f} anos+ {(ys>0).sum()}/{len(ys)}')
for N in (20,55):
    hh=pd.Series(H).rolling(N).max().shift(1).values; ll=pd.Series(L).rolling(N).min().shift(1).values
    for k in (2,3,4):
        run(lambda i:1 if C[i]>hh[i] else (-1 if C[i]<ll[i] else 0),k,f'Donchian D1 {N} dias, trailing {k} ATR')
        run(lambda i:1 if C[i]>hh[i] else 0,k,f'  so compra Donchian {N}, trailing {k} ATR')
# controle: entrada aleatoria
rng=np.random.default_rng(5); rs=rng.choice([-1,0,0,0,0,0,0,0,0,1],n)
run(lambda i:rs[i],3,'CONTROLE aleatorio trailing 3 ATR')
print('buy&hold 2020-2026 ouro: $%.0f por 1 oz'%(C[-1]-C[0]))
