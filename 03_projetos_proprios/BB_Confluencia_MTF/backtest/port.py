exec(open('lab4.py').read().split("\ngrid=")[0])
cfg={'1_Rompimento_3TF (SL1100 TP3300)':('ROMPIMENTO_3TF_M15_M30_H1',11,33,None,None),
     '2_Correcao_BB_tendencia_H4 (SL1100, trail 3000/1500)':('A2_correcao_tendH4_e_H1',11,None,30,15),
     '3_Momentum_Londres_NY (SL1500, trail 2200/1100)':('B2_momentum_Londres_fraco',15,None,22,11)}
P={}
for k,(s,sl,tp,a,t) in cfg.items():
    r=btp(S[s],sl,tp,act=a,trl=t); x=pd.Series(r[:,1],index=T[r[:,0].astype(int)]); P[k]=x.groupby(x.index.normalize()).sum()
    eq=x.cumsum(); y=x.groupby(x.index.year).sum().round(0)
    print(f"{k:52s} {len(x)} op {(x>0).mean()*100:.0f}% total {x.sum():+.0f} queda {(eq.cummax()-eq).max():.0f} anos+ {(y>0).sum()}/7 {list(y.astype(int))}")
D=pd.DataFrame(P).fillna(0)
print('\ncorrelacao diaria:\n',D.corr().round(2).to_string())
tot=D.sum(1); eq=tot.cumsum(); y=tot.groupby(tot.index.year).sum().round(0); mo=tot.groupby(tot.index.to_period('M')).sum()
print(f"\nCARTEIRA 3 estrategias (0,01 cada): total {tot.sum():+.0f} queda {(eq.cummax()-eq).max():.0f} anos {list(y.astype(int))} meses positivos {(mo>0).mean()*100:.0f}%")
for k in P: 
    m=D[k].groupby(D.index.to_period('M')).sum(); print(f'  {k[:30]} meses positivos {(m>0).mean()*100:.0f}%')
