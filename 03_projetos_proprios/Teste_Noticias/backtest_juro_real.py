import pandas as pd, numpy as np
src=open('backtest_noticias.py').read().split("# ---------- datas")[0]
# guardar direcao: sinal na barra anterior a entrada
src=src.replace("E,P=eng(s,O,H,L,C,A,11.,0.,0,a1,11.,0.,0.,192,0.40); trades[k]=pd.Series(P,index=T[E])",
 "E,P=eng(s,O,H,L,C,A,11.,0.,0,a1,11.,0.,0.,192,0.40); trades[k]=pd.DataFrame({'p':P,'d':s[E-1]},index=T[E])")
src=src.replace("E,P=eng(sig,O,H,L,C,A,22.,0.,0,44.,22.,0.,0.,192,0.40); trades['EMA55_H1']=pd.Series(P,index=T[E])",
 "E,P=eng(sig,O,H,L,C,A,22.,0.,0,44.,22.,0.,0.,192,0.40); trades['EMA55_H1']=pd.DataFrame({'p':P,'d':sig[E-1]},index=T[E])")
exec(src)
def serie(f):
    x=pd.read_csv(f,index_col=0,parse_dates=True).iloc[:,0]; x=pd.to_numeric(x,errors='coerce').dropna()
    return x
ry=serie('DFII10.csv'); usd=serie('DTWEXBGS.csv')
pf=lambda v:v[v>0].sum()/max(1e-9,-v[v<0].sum())
def regime(x,n):
    # +1 = bom p/ ouro (juro real/dolar caindo vs media de n dias). Usa so o dado do dia ANTERIOR (sem olhar o futuro)
    g=np.sign(x.rolling(n).mean()-x).shift(1)
    return g
def aplica(df,g):
    gd=g.reindex(df.index.normalize(),method='ffill').values
    ok=(gd==df.d.values)|np.isnan(gd)
    return df[ok], df[~ok]
for k,df in trades.items():
    df=df[(df.index>='2020-01-01')]
    y=df.index.year
    base=df.p.values
    print(f'\n### {k}: base {len(df)} ops PF {pf(base):.2f} total ${base.sum():+.0f}')
    for nome,x in (('juro real',ry),('dolar',usd)):
        for n in (10,20,50):
            a,b=aplica(df,regime(x,n))
            ya=a.index.year; ys=a.p.groupby(ya).sum()
            per=[pf(a.p[(ya<=2022)].values),pf(a.p[ya==2023].values),pf(a.p[ya>=2024].values)]
            print(f'  so a favor do {nome:9s} (media {n:2d}d): {len(a):4d} ops PF {pf(a.p.values):.2f} [{per[0]:.2f}/{per[1]:.2f}/{per[2]:.2f}] total ${a.p.sum():+5.0f} anos+ {(ys>0).sum()}/7 | contra: {len(b):4d} ops PF {pf(b.p.values):.2f} ${b.p.sum():+5.0f}')
