exec(open('mass3.py').read().split("\nrng=np.random.default_rng(11)")[0])
d=pd.read_pickle('mass3.pkl'); d['pass']=(d.n_tr>=150)&(d.pf_tr>=1.2)&(d.usd_va>0)&(d.pf_va>=1.1)
r=d[d.tipo=='REAL']; c=d[d.tipo=='CONTROLE']
ex=(r.groupby(['gatilho','direcao'])['pass'].sum()-c.groupby(['gatilho','direcao'])['pass'].sum()).sort_values(ascending=False)
fams=list(ex.index[:20])                                   # escolha so por treino/validacao
@numba.njit
def eng(sig,O,H,L,C,sl,tp1,trail,cost,hold):
    n=len(sig); ent=np.empty(n,np.int64); pnl=np.empty(n); k=0; i=0
    while i<n-2:
        dd=sig[i]
        if dd==0: i+=1; continue
        e=i+1; en=O[e]; s=en-dd*sl; best=en; hit=False; rr=0.0; done=False; j=e
        while j<min(e+hold,n):
            if (dd==1 and L[j]<=s) or (dd==-1 and H[j]>=s): rr=dd*(s-en); done=True; break
            if not hit and ((dd==1 and H[j]>=en+dd*tp1) or (dd==-1 and L[j]<=en+dd*tp1)):
                if trail==0.0: rr=tp1; done=True; break
                hit=True
                if (en-s)*dd>0: s=en
            if dd==1: best=max(best,H[j])
            else: best=min(best,L[j])
            if hit:
                ns=best-dd*trail
                if (ns-s)*dd>0: s=ns
            j+=1
        if not done:
            j=min(j,n-1); rr=dd*(C[j]-en)
        ent[k]=e; pnl[k]=rr-cost; k+=1; i=j+1
    return ent[:k],pnl[:k]
def mk(row):
    base=(TR[row.gatilho]*(1 if row.direcao=='segue' else -1)).astype(np.int8)
    mb=np.ones(n,bool); ms=np.ones(n,bool)
    if row.filtro!='nenhum':
        for nm in row.filtro.split('+'): mb&=BF[nm](1); ms&=BF[nm](-1)
    return np.where(((base==1)&mb)|((base==-1)&ms),base,0).astype(np.int8)
series={}; info={}
MAXS=10
for g_,dr in fams:
    if len(series)>=MAXS: break
    x=r[(r.gatilho==g_)&(r.direcao==dr)&r['pass']].copy(); x['score']=np.minimum(x.pf_tr,x.pf_va)
    x=x.sort_values('score',ascending=False)
    for _,row in x.head(30).iterrows():
        e,p=eng(mk(row),O,H,L,C,row.sl,row.tp,row.trail,0.40,192)
        s=pd.Series(p,index=T[e]).groupby(T[e].normalize()).sum(); s0=s[s.index<'2024']
        if any(abs(s0.corr(v[v.index<'2024']))>0.35 for v in series.values()): continue
        key=f"{g_}|{dr}|{row.filtro}|SL{int(row.sl*100)} TP{int(row.tp*100)} trail{int(row.trail*100)}"
        series[key]=s; info[key]=(len(p)/83,row.pf_tr,row.pf_va); break
D=pd.DataFrame(series).fillna(0)
for k in series:
    v=D[k]; print(f"  {k:62s} op/mes {info[k][0]:4.1f} PF tr {info[k][1]:.2f} va {info[k][2]:.2f} | 20-23 {v[v.index<'2024'].sum():+5.0f} | INTOCADO 24-26 {v[v.index>='2024'].sum():+5.0f}")
tot=D.sum(axis=1)
for lab,a,b in (('2020-2023 (escolha)','2000','2024'),('2024-2026 INTOCADO','2024','2100')):
    v=tot[(tot.index>=a)&(tot.index<b)]; mo=v.groupby(v.index.to_period('M')).sum(); eq=v.cumsum()
    print(f"CARTEIRA {len(series)} estrat. 0,01 cada | {lab}: media/mes ${mo.mean():.0f} | meses+ {(mo>0).mean()*100:.0f}% | pior mes ${mo.min():.0f} | queda ${(eq.cummax()-eq).max():.0f}")
D.to_pickle('mport3.pkl')
