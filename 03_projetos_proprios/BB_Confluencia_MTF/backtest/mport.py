exec(open('mass.py').read().split("\nrows=[]; rng")[0])
df=pd.read_pickle('mass.pkl')
def build(tipo,seed=7):
    x=df[(df.tipo==tipo)&(df.n_tr>=150)&(df.pf_tr>=1.2)&(df.usd_va>0)&(df.pf_va>=1.1)].copy()
    x['score']=x.pf_tr*x.pf_va; x=x.sort_values('score',ascending=False).drop_duplicates(['gatilho','direcao','filtro'])
    rng=np.random.default_rng(seed); series={}; chosen=[]
    for _,r in x.iterrows():
        if tipo=='REAL':
            base=(TR[r.gatilho]*(1 if r.direcao=='segue' else -1)).astype(np.int8); f=FI[r.filtro]
            sig=np.where(((base==1)&fmask(f,1))|((base==-1)&fmask(f,-1)),base,0).astype(np.int8)
        else: continue
        e,p=engine(sig,O,H,L,C,r.sl,r.tp,r.trail,0.40,192)
        s=pd.Series(p,index=T[e]).groupby(T[e].normalize()).sum()
        tr_=s[s.index<'2024']
        if any(abs(tr_.corr(series[c][series[c].index<'2024']))>0.4 for c in series): continue
        series[f"{r.gatilho}|{r.direcao}|{r.filtro}|SL{int(r.sl*100)} TP{int(r.tp*100)} trail{int(r.trail*100)}"]=s
        if len(series)>=10: break
    return series
S_=build('REAL'); D=pd.DataFrame(S_).fillna(0)
for k in S_: 
    v=D[k]; print(f"  {k:70s} 20-23 {v[v.index<'2024'].sum():+5.0f} | 24-26 {v[v.index>='2024'].sum():+5.0f}")
tot=D.sum(axis=1)
for lab,per in (('2020-2023 (escolha)',(None,'2024')),('2024-2026 (INTOCADO)',('2024',None))):
    v=tot[(tot.index>=per[0]) if per[0] else (tot.index<per[1])]
    mo=v.groupby(v.index.to_period('M')).sum(); eq=v.cumsum()
    print(f"CARTEIRA {len(S_)} estrategias, 0,01 cada, {lab}: media/mes ${mo.mean():.0f} | meses+ {(mo>0).mean()*100:.0f}% | pior mes ${mo.min():.0f} | queda ${(eq.cummax()-eq).max():.0f}")
D.to_pickle('mport_daily.pkl')
