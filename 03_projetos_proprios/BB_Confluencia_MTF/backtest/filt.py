exec(open('port.py').read().split("\nP={}")[0])
atr_rank=pd.Series(ATR).rolling(96*60,min_periods=500).rank(pct=True).values
dow=T.dayofweek.values
def ev(sig,sl,tp,a,t):
    r=btp(sig,sl,tp,act=a,trl=t); tt=T[r[:,0].astype(int)]
    tr=r[tt<'2024',1]; te=r[tt>='2024',1]
    pf=lambda x:x[x>0].sum()/max(1e-9,-x[x<0].sum())
    return len(r),tr.sum(),pf(tr),te.sum(),pf(te),r
filters={'sem filtro':np.ones(n,bool),
 'Londres+NY 07-17 UTC':(hour>=7)&(hour<17),'NY 12-20 UTC':(hour>=12)&(hour<20),'Asia 00-07':hour<7,
 'volatilidade alta (ATR>mediana)':atr_rank>0.5,'volatilidade baixa':atr_rank<=0.5,
 'sem segunda':dow!=0,'sem sexta':dow!=4,'ter-qui':(dow>=1)&(dow<=3)}
for k,(s,sl,tp,a,t) in cfg.items():
    print('\n==',k)
    base=None
    for fn,mask in filters.items():
        if k.startswith('3_') and fn.startswith(('Londres','NY','Asia')): continue
        nn,a1,p1,b1,p2,_=ev(np.where(mask,S[s],0),sl,tp,a,t)
        print(f"  {fn:32s} op {nn:5d} | treino {a1:+6.0f} PF {p1:.2f} | teste {b1:+6.0f} PF {p2:.2f}")
