import pandas as pd, numpy as np, numba, itertools
src=open('/home/user/Indicadores-/03_projetos_proprios/Nexus_Gold_M15_Trio/robo/backtest_saidas_ng1.py').read()
eng_src=src[src.index('@numba.njit'):src.index('yr=T.year')]
exec(eng_src)
d=pd.read_csv('data/big.csv',parse_dates=['datetime'],index_col='datetime')
pf=lambda v:v[v>0].sum()/max(1e-9,-v[v<0].sum())
def bars(tf): return d.resample(tf).agg({'open':'first','high':'max','low':'min','close':'last'}).dropna()
for tf,ftf in (('1h','4h'),('4h','1D')):
    m=bars(tf); O,H,L,C=[m[c].values for c in ('open','high','low','close')]; n=len(C); T=m.index
    pc=np.r_[C[0],C[:-1]]; A=pd.Series(np.maximum(H-L,np.maximum(abs(H-pc),abs(L-pc)))).ewm(alpha=1/14).mean().values
    f=bars(ftf).close; t=np.sign(f.ewm(span=50).mean()-f.ewm(span=200).mean()).shift(1)  # vela fechada
    trd=t.reindex(T,method='ffill').fillna(0).values
    e=pd.Series(C).ewm(span=55,adjust=False).mean().values
    fa=pd.Series(H-e).rolling(20).max().values>1.5*A; fb=pd.Series(e-L).rolling(20).max().values>1.5*A
    pa=np.roll(L,1)>np.roll(e,1); pb=np.roll(H,1)<np.roll(e,1)
    sig=np.zeros(n,np.int64); sig[(e>np.roll(e,8))&(L<=e)&(C>e)&fa&pa]=1; sig[(e<np.roll(e,8))&(H>=e)&(C<e)&fb&pb]=-1
    sig[(sig!=0)&(sig!=trd)]=0
    yr=T.year.values; print(f'===== EMA55 recuo em {tf} (filtro {ftf}) sinais {abs(sig).sum()} =====')
    res=[]
    for SL,k1 in itertools.product((11.,22.,33.,44.),(1.5,2.0,3.0)):
        E,P=eng(sig,O,H,L,C,A,SL,0.,0,SL*k1,SL,0.,0.,192,0.40)
        y=yr[E]; ys=pd.Series(P).groupby(y).sum()
        res.append(f'  SL{int(SL*100)} alvo1 {int(SL*k1*100)} movel {int(SL*100)}: ops {len(P)} | PF {pf(P[y<=2022]):.2f}/{pf(P[y==2023]):.2f}/{pf(P[y>=2024]):.2f} | total ${P.sum():+5.0f} | anos+ {(ys>0).sum()}/{len(ys)}')
    print('\n'.join(res))
