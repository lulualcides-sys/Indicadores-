exec(open('entries.py').read().split("\nmodes=")[0])
pf=lambda v:v[v>0].sum()/max(1e-9,-v[v<0].sum())
F={'tendH4':lambda d:h4T==d,'forte':lambda d:d*body>0.5,'muito_forte':lambda d:d*body>0.65,
   'rsi':lambda d:np.where(d==1,RSI>50,RSI<50),'atr_alto':lambda d:pd.Series(ATR).rolling(2000,min_periods=200).rank(pct=True).values>0.3}
def filt(sig,names):
    s=sig.copy()
    for nm in names:
        for d in (1,-1):
            m=(s==d)&~F[nm](d); s[m]=0
    return s
tests={'1_3TF':('ROMPIMENTO_3TF_M15_M30_H1',11,16,11,[['tendH4'],['tendH4','forte'],['tendH4','muito_forte'],['tendH4','atr_alto'],['tendH4','rsi']]),
 '2_Correcao':('A2_correcao_tendH4_e_H1',11,30,15,[['forte'],['muito_forte'],['forte','rsi'],['forte','atr_alto']]),
 '3_Momentum':('B2_momentum_Londres_fraco',15,22,11,[['forte'],['forte','tendH4'],['muito_forte'],['forte','atr_alto']])}
for k,(s,sl,a,b,L_) in tests.items():
    print('\n==',k)
    for names in L_:
        r=run(filt(S[s],names),'base',sl,a,b); x=pd.Series(r[:,1],index=T[r[:,0].astype(int)]); eq=x.cumsum(); y=x.groupby(x.index.year).sum()
        tr,te=x[x.index<'2024'],x[x.index>='2024']
        print(f"  {'+'.join(names):22s} op {len(x):4d} {(x>0).mean()*100:3.0f}% | total {x.sum():+6.0f} queda {(eq.cummax()-eq).max():4.0f} | treino PF {pf(tr):.2f} | teste PF {pf(te):.2f} | anos+ {(y>0).sum()}/7")
