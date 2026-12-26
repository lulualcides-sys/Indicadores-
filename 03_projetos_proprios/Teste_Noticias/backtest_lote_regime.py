exec(open('backtest_juro_real.py').read().split("for k,df in trades.items():")[0])
def dd(x):
    eq=x.cumsum(); return (eq.cummax()-eq).max()
rows={}
for n in (10,20):
  g=regime(ry,n)
  allp=[]
  for k,df in trades.items():
    df=df[df.index>='2020-01-01']
    gd=g.reindex(df.index.normalize(),method='ffill').values
    fav=(gd==df.d.values)
    mult=np.where(fav,2.0,1.0)
    for nome,m in (('fixo 0,01',np.ones(len(df))),('regime 0,02/0,01',mult),('fixo 0,02',np.full(len(df),2.0))):
        x=pd.Series(df.p.values*m,index=df.index)
        rows.setdefault((n,nome),[]).append(x)
for (n,nome),lst in rows.items():
    x=pd.concat(lst).sort_index(); ys=x.groupby(x.index.year).sum()
    for lab,s in (('so NG1',lst[0]),('3 robos',x)):
        s=s.sort_index(); y=s.groupby(s.index.year).sum()
        print(f'media {n}d | {nome:17s} | {lab:7s}: lucro ${s.sum():+6.0f} queda max ${dd(s):4.0f} lucro/queda {s.sum()/dd(s):4.1f} anos+ {(y>0).sum()}/7 pior ano ${y.min():+.0f}')
