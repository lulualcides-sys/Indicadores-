import pandas as pd, numpy as np
R='/home/user/Indicadores-/03_projetos_proprios/Nexus_Gold_M15_Trio/robo/'
exec(open(R+'backtest_ng1_mais_ema55.py').read().replace('backtest_recuo_ema55.py',R+'backtest_recuo_ema55.py').split("\nS={}")[0])
M15T=T.copy()
trades={}
for k,s,a1 in (('NG1',s1,22.),('EMA55_M15',sig,16.)):
    E,P=eng(s,O,H,L,C,A,11.,0.,0,a1,11.,0.,0.,192,0.40); trades[k]=pd.Series(P,index=T[E])
d=pd.read_csv('data/big.csv',parse_dates=['datetime'],index_col='datetime')
src=open(R+'backtest_ema55_h1_h4.py').read()
exec(src[src.index("def bars"):src.index("for tf,ftf")])
tf,ftf='1h','4h'; exec(src[src.index("    m=bars(tf)"):src.index("    yr=T.year")].replace('\n    ','\n')[4:])
E,P=eng(sig,O,H,L,C,A,22.,0.,0,44.,22.,0.,0.,192,0.40); trades['EMA55_H1']=pd.Series(P,index=T[E])
# ---------- datas das noticias (horario do servidor: 8:30 ET=15:30, 14:00 ET=21:00)
fomc="""2020-01-29 2020-04-29 2020-06-10 2020-07-29 2020-09-16 2020-11-05 2020-12-16
2021-01-27 2021-03-17 2021-04-28 2021-06-16 2021-07-28 2021-09-22 2021-11-03 2021-12-15
2022-01-26 2022-03-16 2022-05-04 2022-06-15 2022-07-27 2022-09-21 2022-11-02 2022-12-14
2023-02-01 2023-03-22 2023-05-03 2023-06-14 2023-07-26 2023-09-20 2023-11-01 2023-12-13
2024-01-31 2024-03-20 2024-05-01 2024-06-12 2024-07-31 2024-09-18 2024-11-07 2024-12-18
2025-01-29 2025-03-19 2025-05-07 2025-06-18 2025-07-30 2025-09-17 2025-10-29 2025-12-10
2026-01-28 2026-03-18 2026-04-29 2026-06-17 2026-07-29 2026-09-16 2026-10-28""".split()
m15=d.resample('15min').agg({'open':'first','high':'max','low':'min','close':'last'}).dropna()
rng=(m15.high-m15.low)
ev=[]
for x in fomc:
    t=pd.Timestamp(x+' 21:00')
    if t in rng.index: ev.append(('FOMC',t))
# NFP / CPI: dia com maior vela das 15:30 entre candidatos (datas aproximadas, conferidas pela volatilidade)
r1530=rng[(rng.index.hour==15)&(rng.index.minute==30)]
for per,g in r1530.groupby(r1530.index.to_period('M')):
    nf=g[(g.index.dayofweek==4)&(g.index.day<=10)]
    if len(nf): ev.append(('NFP',nf.idxmax()))
    cp=g[(g.index.day>=10)&(g.index.day<=15)&(g.index.dayofweek<5)]
    if len(nf): cp=cp.drop(nf.idxmax(),errors='ignore')
    if len(cp): ev.append(('CPI',cp.idxmax()))
EV=pd.DataFrame(ev,columns=['tipo','t']).sort_values('t')
med=rng.rolling(96*20).median()
EV['spike']=[rng[t]/med[t] for t in EV.t]
print('eventos:',EV.tipo.value_counts().to_dict(),'| vela da noticia / mediana:',EV.groupby('tipo').spike.median().round(1).to_dict())
pf=lambda v:v[v>0].sum()/max(1e-9,-v[v<0].sum())
print('\n=== ROBOS: operacoes abertas de 24h antes ate 3h depois da noticia ===')
for k,s in trades.items():
    hit=np.zeros(len(s),bool)
    for t in EV.t: hit|=(s.index>=t-pd.Timedelta(hours=24))&(s.index<=t+pd.Timedelta(hours=3))
    a,b=s[hit],s[~hit]
    print(f'{k:10s} perto de noticia: {len(a):4d} ops PF {pf(a.values):.2f} total ${a.sum():+6.0f} | resto: {len(b):4d} ops PF {pf(b.values):.2f} total ${b.sum():+6.0f} | desligar nos dias: total {b.sum()-s.sum():+.0f}')
    for ty in ('FOMC','NFP','CPI'):
        h=np.zeros(len(s),bool)
        for t in EV[EV.tipo==ty].t: h|=(s.index>=t-pd.Timedelta(hours=24))&(s.index<=t+pd.Timedelta(hours=3))
        print(f'      {ty}: {h.sum():3d} ops PF {pf(s[h].values):.2f} total ${s[h].sum():+5.0f}')
# ---------- continuidade depois da noticia (M1 para a gestao)
O1,H1_,L1,C1=[d[c].values for c in ('open','high','low','close')]; idx=d.index
def sim(e_i,dirn,sl,mode):
    en=O1[e_i]; best=en; s=sl
    for j in range(e_i,min(e_i+60*24,len(C1))):
        if (dirn>0 and L1[j]<=s) or (dirn<0 and H1_[j]>=s): return dirn*(s-en)
        best=max(best,H1_[j]) if dirn>0 else min(best,L1[j]); fav=dirn*(best-en)
        if mode=='ng1' and fav>=16: ns=best-dirn*11; ns=max(ns,en) if dirn>0 else min(ns,en); s=max(s,ns) if dirn>0 else min(s,ns)
        if mode=='2R':
            tp=en+dirn*2*abs(en-sl)
            if (dirn>0 and H1_[j]>=tp) or (dirn<0 and L1[j]<=tp): return dirn*(tp-en)
    return dirn*(C1[j]-en)
def cont(times,label):
    out={'ng1':[],'2R':[]}; yrs=[]
    for t in times:
        if t not in m15.index: continue
        i=m15.index.get_loc(t); w=m15.iloc[i:i+3]; hi,lo=w.high.max(),w.low.min(); mid=(hi+lo)/2
        for k in range(i+3,min(i+11,len(m15))):
            c=m15.close.iloc[k]; dirn=1 if c>hi else (-1 if c<lo else 0)
            if dirn==0: continue
            te=m15.index[k]+pd.Timedelta(minutes=15); e_i=idx.searchsorted(te)
            if e_i>=len(C1): break
            sl=mid
            if abs(O1[e_i]-sl)<3: sl=O1[e_i]-dirn*3
            for mode in out: out[mode].append(sim(e_i,dirn,sl,mode)-0.4)
            yrs.append(t.year); break
    for mode,v in out.items():
        v=np.array(v); ys=pd.Series(v).groupby(yrs).sum()
        print(f'  {label:22s} saida {mode:3s}: {len(v):3d} ops acerto {(v>0).mean()*100:3.0f}% PF {pf(v):.2f} total ${v.sum():+6.0f} anos+ {(ys>0).sum()}/{len(ys)}')
print('\n=== CONTINUIDADE: espera 45 min, entra no 1o fechamento M15 fora da faixa (ate 2h), stop no meio da faixa, lote 0,01 ===')
for ty in ('FOMC','NFP','CPI'): cont(EV[EV.tipo==ty].t,ty)
rs=np.random.default_rng(3); days=pd.Series(m15.index[(m15.index.hour==15)&(m15.index.minute==30)])
cont(days.sample(400,random_state=1).sort_values(),'CONTROLE 15:30 comum')
days21=pd.Series(m15.index[(m15.index.hour==21)&(m15.index.minute==0)])
cont(days21.sample(400,random_state=1).sort_values(),'CONTROLE 21:00 comum')
