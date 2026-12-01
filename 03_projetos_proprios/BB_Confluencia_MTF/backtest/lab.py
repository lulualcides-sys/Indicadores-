import pandas as pd, numpy as np, itertools, pickle
m1=pd.read_csv('data/big.csv',parse_dates=['datetime']).set_index('datetime')
def rs(r): return m1.resample(r,label='left',closed='left').agg({'open':'first','high':'max','low':'min','close':'last'}).dropna()
m=rs('15min'); h=rs('60min')
O,H,L,C=[m[c].values for c in 'open high low close'.split()]; T=m.index; n=len(C)
tr=np.maximum(H-L,np.maximum(abs(H-np.r_[C[0],C[:-1]]),abs(L-np.r_[C[0],C[:-1]])))
ATR=pd.Series(tr).rolling(14).mean().values
def ema(x,k): return pd.Series(x).ewm(span=k,adjust=False).mean().values
# H1 alinhado (ultima H1 fechada no fechamento da M15)
hc=h.copy(); hc.index=hc.index+pd.Timedelta('1h')
hc['e50']=ema(h.close.values,50); hc['e200']=ema(h.close.values,200)
HA=hc.reindex(T+pd.Timedelta('15min'),method='ffill')
hT=np.sign(HA.e50.values-HA.e200.values)          # tendencia H1
hour=T.hour.values; minute=T.minute.values
COST=0.40
def bt(sig,sl_a,tp_a,hold=48):
    out=[];i=0
    while i<n-2:
        d=sig[i]
        if d==0 or np.isnan(ATR[i]): i+=1; continue
        e=i+1;en=O[e];a=ATR[i];sl=en-d*sl_a*a;tp=en+d*tp_a*a;r=None
        for j in range(e,min(e+hold,n)):
            if (L[j]<=sl if d==1 else H[j]>=sl): r=-sl_a*a;break
            if (H[j]>=tp if d==1 else L[j]<=tp): r=tp_a*a;break
        if r is None: r=d*(C[j]-en)
        out.append((e,r-COST)); i=j+1
    return np.array(out) if out else np.zeros((0,2))
def stats(res,lo,hi):
    if len(res)==0: return (0,0,0)
    t=T[res[:,0].astype(int)]; x=res[(t>=lo)&(t<hi),1]
    if len(x)==0: return (0,0,0)
    pf=x[x>0].sum()/max(1e-9,-x[x<0].sum()); return (len(x),x.sum(),pf)
S={}
# 1 Rompimento da faixa asiatica (00-07 UTC) na abertura de Londres/NY
day=T.normalize()
asia=m[(hour<7)].groupby(day[hour<7]).agg(ah=('high','max'),al=('low','min'))
AH=asia.ah.reindex(day).values; AL=asia.al.reindex(day).values
for win in ((7,11),(7,16),(12,16)):
    inwin=(hour>=win[0])&(hour<win[1])
    s=np.zeros(n,int); s[inwin&(C>AH)&(np.r_[0,C[:-1]]<=np.r_[0,AH[:-1]])]=1
    s[inwin&(C<AL)&(np.r_[0,C[:-1]]>=np.r_[0,AL[:-1]])]=-1
    S[f'asia_break_{win}']=s; S[f'asia_break_{win}_trendH1']=np.where(s==hT,s,0)
# 2 Pullback na EMA20 M15 a favor da tendencia H1
e20=ema(C,20); e50=ema(C,50)
for f in (1,):
    s=np.zeros(n,int)
    s[(hT==1)&(e20>e50)&(L<=e20)&(C>e20)&(C>O)]=1
    s[(hT==-1)&(e20<e50)&(H>=e20)&(C<e20)&(C<O)]=-1
    S['pullback_ema20_H1']=s
    S['pullback_ema20_H1_7a17']=np.where((hour>=7)&(hour<17),s,0)
# 3 Squeeze de Bollinger (largura no menor 20% de 100 velas) e fechamento fora
mid=pd.Series(C).rolling(20).mean().values; sd=pd.Series(C).rolling(20).std(ddof=0).values
up,lo_=mid+2*sd,mid-2*sd; bw=(up-lo_)/mid
q=pd.Series(bw).rolling(100).quantile(0.2).values; sq=np.r_[False,(bw<=q)[:-1]]
s=np.zeros(n,int); s[sq&(C>up)]=1; s[sq&(C<lo_)]=-1
S['bb_squeeze']=s; S['bb_squeeze_trendH1']=np.where(s==hT,s,0)
# 4 RSI2 extremo a favor da tendencia H1 (reversao curta)
d_=np.diff(C,prepend=C[0]); up2=pd.Series(np.maximum(d_,0)).ewm(alpha=.5).mean(); dn2=pd.Series(np.maximum(-d_,0)).ewm(alpha=.5).mean()
rsi2=(100-100/(1+up2/dn2)).values
s=np.zeros(n,int); s[(hT==1)&(rsi2<10)]=1; s[(hT==-1)&(rsi2>90)]=-1
S['rsi2_trendH1']=s
# 5 Donchian 20 M15 a favor do H1
dh=pd.Series(H).rolling(20).max().shift(1).values; dl=pd.Series(L).rolling(20).min().shift(1).values
s=np.zeros(n,int); s[(C>dh)&(hT==1)]=1; s[(C<dl)&(hT==-1)]=-1
S['donchian20_trendH1']=s; S['donchian20_trendH1_7a17']=np.where((hour>=7)&(hour<17),s,0)
rows=[]
for name,sig in S.items():
    for sl_a,tp_a in itertools.product((1.0,1.5,2.0),(1.5,2.0,3.0)):
        r=bt(sig,sl_a,tp_a)
        tr_=stats(r,pd.Timestamp('2020'),pd.Timestamp('2024')); te=stats(r,pd.Timestamp('2024'),pd.Timestamp('2027'))
        yrs=[stats(r,pd.Timestamp(str(y)),pd.Timestamp(str(y+1)))[1] for y in range(2020,2027)]
        rows.append(dict(strat=name,sl=sl_a,tp=tp_a,n_tr=tr_[0],usd_tr=round(tr_[1]),pf_tr=round(tr_[2],2),n_te=te[0],usd_te=round(te[1]),pf_te=round(te[2],2),anos_pos=sum(y>0 for y in yrs),anos=[round(y) for y in yrs]))
df=pd.DataFrame(rows); df.to_pickle('lab.pkl')
pd.set_option('display.width',250); pd.set_option('display.max_colwidth',60)
best=df.sort_values('pf_tr',ascending=False).groupby('strat').head(1)
print(best.to_string(index=False))
