R='/home/user/Indicadores-/03_projetos_proprios/Nexus_Gold_M15_Trio/robo/'
exec(open(R+'backtest_ng1_mais_ema55.py').read().replace('backtest_recuo_ema55.py',R+'backtest_recuo_ema55.py').split("\nD=pd.DataFrame")[0])
E,P=eng(s1,O,H,L,C,A,11.,0.,0,22.,11.,0.,0.,192,0.40); x=pd.Series(P,index=T[E]); S['NG1_a2200']=x.groupby(x.index.normalize()).sum()
src=open(R+'backtest_ema55_h1_h4.py').read()
exec(src[src.index("d=pd.read_csv"):src.index("for tf,ftf")].replace("data/big.csv","/tmp/claude-0/-home-user-Indicadores-/da00b375-e3c8-57b7-b6e4-a466ad5172be/scratchpad/data/big.csv"))
body=src[src.index("    m=bars(tf)"):src.index("    yr=T.year")]
tf,ftf='1h','4h'; exec(body.replace('\n    ','\n')[4:])
for sl,a1 in ((22.,33.),(22.,44.)):
    E,P=eng(sig,O,H,L,C,A,sl,0.,0,a1,sl,0.,0.,192,0.40); x=pd.Series(P,index=T[E]); S[f'H1_{int(a1*100)}']=x.groupby(x.index.normalize()).sum()
D=pd.DataFrame(S).fillna(0)
print(D.corr().round(2))
def show(cols):
    t=D[cols].sum(axis=1); eq=t.cumsum(); y=t.groupby(t.index.year).sum()
    print(f"{'+'.join(cols):35s} total ${t.sum():+6.0f} queda ${(eq.cummax()-eq).max():4.0f} anos+ {(y>0).sum()}/7 {list(y.round(0).astype(int))}")
for c in D.columns: show([c])
show(['NG1','EMA55']); show(['NG1','EMA55','H1_4400']); show(['NG1','EMA55','H1_3300']); show(['NG1_a2200','EMA55','H1_4400']); show(['NG1','H1_4400'])
