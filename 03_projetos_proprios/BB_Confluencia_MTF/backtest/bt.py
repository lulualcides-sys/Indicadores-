import pandas as pd, numpy as np, sys
m1=pd.read_csv('sys.argv[1]',parse_dates=['datetime']).set_index('datetime')
def rs(r): return m1.resample(r,label='left',closed='left').agg({'open':'first','high':'max','low':'min','close':'last'}).dropna()
def bb(df,n=20,d=2.0):
    m=df.close.rolling(n).mean(); s=df.close.rolling(n).std(ddof=0)
    df=df.copy(); df['mid']=m; df['up']=m+d*s; df['lo']=m-d*s; return df
m15,m30,h1=bb(rs('15min')),bb(rs('30min')),bb(rs('60min'))
# alinha: valor da ultima vela FECHADA de cada TF no fechamento da vela M15
T=m15.index+pd.Timedelta('15min')
def align(df,per):
    c=df.copy(); c.index=c.index+pd.Timedelta(per)   # indexa pelo horario de fechamento
    return c[['up','mid','lo','close']].reindex(T,method='ffill').values
A30,A60=align(m30,'30min'),align(h1,'60min')
tr=pd.concat([m15.high-m15.low,(m15.high-m15.close.shift()).abs(),(m15.low-m15.close.shift()).abs()],axis=1).max(axis=1)
atr=tr.rolling(14).mean().values
O,H,L,C=[m15[c].values for c in ['open','high','low','close']]
U=np.c_[m15.up.values,A30[:,0],A60[:,0]]; D=np.c_[m15.lo.values,A30[:,2],A60[:,2]]
COST=0.60  # spread 0.40 + slippage 0.10 por lado (USD/oz)
def run(near=10,slb=0.3,tps=(1,1.5,2),hold=32,mode='toque'):
    w=U-D; tol=w*near/100
    nearUp=(H[:,None]>=U-tol).all(1); nearLo=(L[:,None]<=D+tol).all(1)
    ok=~np.isnan(U).any(1)&~np.isnan(D).any(1)&~np.isnan(atr)
    sell=nearUp&~nearLo&ok; buy=nearLo&~nearUp&ok
    tr=[]; i=0; n=len(C)
    while i<n-2:
        d=1 if buy[i] else (-1 if sell[i] else 0)
        if not d: i+=1; continue
        e=i+1; en=O[e]; sl=L[i]-slb*atr[i] if d==1 else H[i]+slb*atr[i]; R=abs(en-sl)
        if (en-sl)*d<=0: i+=1; continue
        tp=[en+d*k*R for k in tps]; done=[0]*3; left=3; pnl=0; j=e
        while j<n:
            if (L[j]<=sl if d==1 else H[j]>=sl): pnl+=left*d*(sl-en)/3; left=0; break
            for k in range(3):
                if not done[k] and (H[j]>=tp[k] if d==1 else L[j]<=tp[k]): done[k]=1; left-=1; pnl+=d*(tp[k]-en)/3
            if left==0: break
            if j-e+1>=hold: pnl+=left*d*(C[j]-en)/3; left=0; break
            j+=1
        if left: break
        pnl-=COST
        tr.append((m15.index[e],d,pnl,pnl/R)); i=j+1
    t=pd.DataFrame(tr,columns=['t','dir','usd','r'])
    return t
def rep(t,lab):
    if t.empty: print(lab,'sem trades'); return
    g=t.usd>0; eq=t.usd.cumsum(); dd=(eq.cummax()-eq).max()
    pf=t.usd[g].sum()/-t.usd[~g].sum() if (~g).any() else np.inf
    print(f"{lab:38s} trades {len(t):4d} | GREEN {g.sum():4d} RED {(~g).sum():4d} ({g.mean()*100:5.1f}%) | total {t.usd.sum():+8.1f} USD/oz = {t.usd.sum()*100:+8.0f} pts | PF {pf:4.2f} | DD {dd:6.1f} | R {t.r.sum():+6.1f}")
print('Periodo',m1.index[0],'->',m1.index[-1])
t=run(); rep(t,'PADRAO (10%, SL 0.3ATR, 1/1.5/2R)')
for lab,sub in [('  so BUY',t[t.dir==1]),('  so SELL',t[t.dir==-1])]: rep(sub,lab)
t['m']=t.t.dt.strftime('%Y-%m')
for m,s in t.groupby('m'): rep(s,'  mes '+m)
for nr in (0,5,20): rep(run(near=nr),f'variacao: perto {nr}%')
rep(run(tps=(1,1,1)),'variacao: TP unico 1R')
rep(run(tps=(2,2,2)),'variacao: TP unico 2R')
rep(run(hold=8),'variacao: max 8 velas (2h)')
t.to_csv('trades_padrao.csv',index=False)
