exec(open('hullf.py').read().split("\nF={")[0])
n=len(C)
# ADX 14
up=np.r_[0,H[1:]-H[:-1]]; dn=np.r_[0,L[:-1]-L[1:]]
pdm=np.where((up>dn)&(up>0),up,0.); mdm=np.where((dn>up)&(dn>0),dn,0.)
sm=lambda x:pd.Series(x).ewm(alpha=1/14,adjust=False).mean().values
pdi=100*sm(pdm)/np.maximum(atr,1e-9); mdi=100*sm(mdm)/np.maximum(atr,1e-9)
adx=sm(100*np.abs(pdi-mdi)/np.maximum(pdi+mdi,1e-9))
# choppiness 14
trs=pd.Series(tr).rolling(14).sum().values; rngc=pd.Series(H).rolling(14).max().values-pd.Series(L).rolling(14).min().values
chop=100*np.log10(trs/np.maximum(rngc,1e-9))/np.log10(14)
# inclinacao EMA55 em ATR
def esl(k): return np.abs(ema-np.roll(ema,k))/np.maximum(atr,1e-9)
# largura BB percentil
mid=pd.Series(C).rolling(20).mean(); sd=pd.Series(C).rolling(20).std(ddof=0); bw=(4*sd/mid).values
bwk=pd.Series(bw).rolling(3000,min_periods=300).rank(pct=True).values
# cruzamentos da EMA55 nas ultimas 30 velas
side=np.sign(C-ema); cross=pd.Series((side!=np.roll(side,1)).astype(float)).rolling(30).sum().values
two=lambda m:np.where(m,2.,0.)
F={'SEM FILTRO (atual)':TWO}
for v in (20,25,30): F[f'ADX>{v}']=two(adx>v)
for v in (55,50,45): F[f'Choppiness<{v}']=two(chop<v)
for k,v in ((6,1.0),(12,1.5),(12,2.0),(24,2.0),(24,3.0)): F[f'EMA55 inclinada {k}v>{v}ATR']=two(esl(k)>v)
for v in (0.3,0.5): F[f'BB largura>{int(v*100)}%']=two(bwk>v)
for v in (2,3,4): F[f'cruzou EMA55 <= {v}x em 30v']=two(cross<=v)
for lab,ok in F.items():
    ok=np.nan_to_num(ok).astype(np.float64)
    for h4 in (0,1):
        o2=np.where(ok>0,h4T,0.) if h4 else ok
        o2=np.nan_to_num(o2).astype(np.float64)
        E,P=run2(O,H,L,C,hull,ema,atr,o2,2,1.5,288,0.40); y=yr[E]
        x=pd.Series(P,index=T[E]); eq=x.cumsum(); ys=x.groupby(x.index.year).sum()
        print(f"  {lab:30s} H4{h4} op/mes {len(P)/83:5.1f} acerto {(P>0).mean()*100:3.0f}% | PF {pf(P[y<=2022]):.2f}/{pf(P[y==2023]):.2f}/{pf(P[y>=2024]):.2f} | total ${P.sum():+6.0f} queda ${(eq.cummax()-eq).max():4.0f} anos+ {(ys>0).sum()}/7")
