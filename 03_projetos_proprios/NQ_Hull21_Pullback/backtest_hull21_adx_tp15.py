exec(open('backtest_hull21_lateral.py').read().split("\nF={")[0])
for lab,ok in (('sem filtro',TWO),('ADX>=25',np.where(adx>=25,2.,0.)),('ADX>=30',np.where(adx>=30,2.,0.)),('ADX>=35',np.where(adx>=35,2.,0.))):
    E,P=run2(O,H,L,C,hull,ema,atr,ok.astype(np.float64),0,1.5,288,0.40); y=yr[E]
    x=pd.Series(P,index=T[E]); eq=x.cumsum(); ys=x.groupby(x.index.year).sum()
    print(f"TP 1.5R {lab:10s} op/mes {len(P)/83:5.1f} | PF {pf(P[y<=2022]):.2f}/{pf(P[y==2023]):.2f}/{pf(P[y>=2024]):.2f} | total ${P.sum():+6.0f} queda ${(eq.cummax()-eq).max():4.0f} anos+ {(ys>0).sum()}/7")
