import pandas as pd, numpy as np
exec(open('btb.py').read().split("COST=")[0])   # reaproveita dados/sinais M15
mi=m1.index.values; MH,ML,MC=m1.high.values,m1.low.values,m1.close.values
w=U-D; tol=w*0.10
nearUp=(H[:,None]>=U-tol).all(1); nearLo=(L[:,None]<=D+tol).all(1)
okk=~np.isnan(U).any(1)&~np.isnan(D).any(1)
SELL=nearUp&~nearLo&okk; BUY=nearLo&~nearUp&okk
COST=0.40
def run(sl=11.0,tp=13.0,act=None,trail=None,maxh=24*60):
    out=[]; i=0; n=len(C); tidx=m15.index.values
    while i<n-2:
        d=1 if BUY[i] else (-1 if SELL[i] else 0)
        if not d: i+=1; continue
        t0=tidx[i+1]; k=np.searchsorted(mi,t0); en=O[i+1]
        stop=en-d*sl; best=en; target=en+d*tp if tp else None; res=None; kk=k
        for kk in range(k,min(k+maxh,len(mi))):
            hi,lo=MH[kk],ML[kk]
            if (lo<=stop if d==1 else hi>=stop): res=d*(stop-en); break
            if target is not None and (hi>=target if d==1 else lo<=target): res=d*(target-en); break
            best=max(best,hi) if d==1 else min(best,lo)
            if act is not None and d*(best-en)>=act:
                target=None                                  # tira o TP
                ns=best-d*trail
                if (ns-stop)*d>0: stop=ns
        if res is None: res=d*(MC[kk]-en)
        out.append((pd.Timestamp(t0),d,res-COST))
        j=np.searchsorted(tidx,mi[kk],side='right'); i=max(i+1,j)
    return pd.DataFrame(out,columns=['t','dir','usd'])
def rep(t,lab):
    g=t.usd>0; eq=t.usd.cumsum(); dd=(eq.cummax()-eq).max()
    pf=t.usd[g].sum()/-t.usd[~g].sum()
    neg=(t.assign(m=t.t.dt.strftime('%m')).groupby('m').usd.sum()<0).sum()
    print(f"{lab:46s} {len(t):4d} op | GREEN {g.sum():4d} RED {(~g).sum():4d} ({g.mean()*100:4.1f}%) | total {t.usd.sum():+8.1f} USD (lote 0,01) | PF {pf:4.2f} | pior queda {dd:6.1f} USD | meses neg {neg}")
m1.index=pd.to_datetime(m1.index)
print('Periodo',m1.index[0],'->',m1.index[-1])
for lab,kw in [('Fixo: SL 1100 / TP 1300',{}),('Ganhou 500 -> stop 1100 do topo',dict(act=5,trail=11)),
               ('Ganhou 800 -> stop 500 do topo',dict(act=8,trail=5)),('Ganhou 500 -> stop 300 do topo',dict(act=5,trail=3))]:
    t=run(**kw); rep(t,lab)
    y=t.assign(a=t.t.dt.year).groupby('a').usd.sum().round(0); print('   por ano:',dict(y))
