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
for sl,tp,c in ((11,22,0.40),(11,22,0.80),(11,13,0.40)):
    t=seq(sl,tp,c); g=t.usd>0; eq=t.usd.cumsum(); dd=(eq.cummax()-eq).max()
    pf=t.usd[g].sum()/-t.usd[~g].sum()
    print(f"SL {sl*100:.0f} TP {tp*100:.0f} custo {c}: {len(t)} op GREEN {g.sum()} RED {(~g).sum()} ({g.mean()*100:.1f}%) total {t.usd.sum():+.0f} USD PF {pf:.2f} pior queda {dd:.0f} | treino {t[t.t<'2024'].usd.sum():+.0f} teste {t[t.t>='2024'].usd.sum():+.0f}")
    print('   por ano', t.groupby(t.t.dt.year).usd.sum().round(0).to_dict(), '| op/mes ~',round(len(t)/83,1))
    if (sl,tp,c)==(11,22,0.40): t.to_csv('trades_final.csv',index=False)
