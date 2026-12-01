exec(open('entries.py').read().split("\nmodes=")[0])
cfg={'1_3TF+tendH4':('ROMPIMENTO_3TF_M15_M30_H1','tend_H4',11,16,11),'2_Correcao+candle_forte':('A2_correcao_tendH4_e_H1','candle_forte',11,30,15),'3_Momentum+candle_forte':('B2_momentum_Londres_fraco','candle_forte',15,22,11)}
P={}
for k,(s,md,sl,a,b) in cfg.items():
    r=run(S[s],md,sl,a,b); x=pd.Series(r[:,1],index=T[r[:,0].astype(int)]); P[k]=x.groupby(x.index.normalize()).sum()
D=pd.DataFrame(P).fillna(0); print(D.corr().round(2).to_string())
tot=D.sum(axis=1); eq=tot.cumsum(); y=tot.groupby(tot.index.year).sum().round(0); mo=tot.groupby(tot.index.to_period('M')).sum()
print(f"CARTEIRA: total {tot.sum():+.0f} queda {(eq.cummax()-eq).max():.0f} anos {list(y.astype(int))} meses+ {(mo>0).mean()*100:.0f}% pior mes {mo.min():.0f}")
