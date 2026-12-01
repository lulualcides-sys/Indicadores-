import pandas as pd, numpy as np, itertools, numba, time
t0=time.time()
m1=pd.read_csv('data/big.csv',parse_dates=['datetime']).set_index('datetime')
def rs(r): return m1.resample(r,label='left',closed='left').agg({'open':'first','high':'max','low':'min','close':'last'}).dropna()
m=rs('15min'); T=m.index; n=len(m)
O,H,L,C=[m[c].values.astype(np.float64) for c in 'open high low close'.split()]
def ema(x,k): return pd.Series(x).ewm(span=k,adjust=False).mean().values
def bbdf(df):
    df=df.copy(); mm=df.close.rolling(20).mean(); sd=df.close.rolling(20).std(ddof=0)
    df['up']=mm+2*sd; df['mid']=mm; df['lo']=mm-2*sd; df['e50']=ema(df.close.values,50); df['e200']=ema(df.close.values,200); return df
def alignTF(df,per):
    c=df.copy(); c.index=c.index+pd.Timedelta(per); return c.reindex(T+pd.Timedelta('15min'),method='ffill')
M15=bbdf(m); M30=alignTF(bbdf(rs('30min')),'30min'); H1=alignTF(bbdf(rs('60min')),'60min'); H4=alignTF(bbdf(rs('240min')),'240min')
prevC=np.r_[C[0],C[:-1]]
tr=np.maximum(H-L,np.maximum(abs(H-prevC),abs(L-prevC))); ATR=pd.Series(tr).rolling(14).mean().values
hour=T.hour.values; minute=T.minute.values; day=T.normalize()
body=(C-O)/np.maximum(H-L,1e-9)
d_=np.diff(C,prepend=C[0]); up_=pd.Series(np.maximum(d_,0)).ewm(alpha=1/14).mean(); dn_=pd.Series(np.maximum(-d_,0)).ewm(alpha=1/14).mean(); RSI=(100-100/(1+up_/dn_)).values
h4T=np.sign(H4.e50.values-H4.e200.values); h1T=np.sign(H1.close.values-H1.mid.values)
atr_rk=pd.Series(ATR).rolling(5760,min_periods=500).rank(pct=True).values
def sgn(b,s): x=np.zeros(n,np.int8); x[b]=1; x[s]=-1; x[b&s]=0; return x
TR={}
w15=M15.up.values-M15.lo.values
for tol in (0.1,0.2):
    tl=lambda df:(df.up.values-df.lo.values)*tol
    nU=(H>=M15.up.values-tl(M15))&(H>=M30.up.values-tl(M30))&(H>=H1.up.values-tl(H1))
    nL=(L<=M15.lo.values+tl(M15))&(L<=M30.lo.values+tl(M30))&(L<=H1.lo.values+tl(H1))
    TR[f'3TF_toque{int(tol*100)}']=sgn(nU&~nL&(C<M15.up.values),nL&~nU&(C>M15.lo.values))
TR['BB15_toca_fecha_dentro']=sgn((L<=M15.lo.values)&(C>M15.lo.values),(H>=M15.up.values)&(C<M15.up.values))   # +1 = compra na inferior
TR['BB15_fecha_fora']=sgn(C>M15.up.values,C<M15.lo.values)
TR['BBH1_toca']=sgn(L<=H1.lo.values,H>=H1.up.values)
for k in (10,20,40):
    dh=pd.Series(H).rolling(k).max().shift(1).values; dl=pd.Series(L).rolling(k).min().shift(1).values
    TR[f'donchian{k}']=sgn((C>dh)&(prevC<=dh),(C<dl)&(prevC>=dl))
for a,b in ((9,21),(20,50)):
    ea,eb=ema(C,a),ema(C,b); x=np.sign(ea-eb); xp=np.r_[0,x[:-1]]
    TR[f'ema{a}x{b}']=sgn((x==1)&(xp==-1),(x==-1)&(xp==1))
rp=np.r_[50,RSI[:-1]]
TR['rsi_cruza50']=sgn((RSI>50)&(rp<=50),(RSI<50)&(rp>=50))
TR['rsi_30_70_volta']=sgn((RSI>30)&(rp<=30),(RSI<70)&(rp>=70))
lon=pd.Series(np.where(hour==7,O,np.nan)).groupby(day).transform('first').values; mv=C-lon
for th in (0.25,0.5,1.0):
    at=(minute==45)&(hour>=8)&(hour<=16)
    TR[f'momentum_londres_{th}']=sgn(at&(mv>th*ATR*4),at&(mv<-th*ATR*4))
dd=m.groupby(day).agg(dh=('high','max'),dl=('low','min'))
PDH=dd.dh.shift(1).reindex(day).values; PDL=dd.dl.shift(1).reindex(day).values
TR['max_min_dia_ant_rompe']=sgn((C>PDH)&(prevC<=PDH),(C<PDL)&(prevC>=PDL))
e20=ema(C,20); TR['pullback_ema20']=sgn((L<=e20)&(C>e20)&(C>O),(H>=e20)&(C<e20)&(C<O))
TR['candle_forte_grande']=sgn((body>0.6)&((H-L)>1.2*ATR),(body<-0.6)&((H-L)>1.2*ATR))
for k in (3,5,10):
    sh=pd.Series(H).rolling(2*k+1,center=True).max().values==H; sl_=pd.Series(L).rolling(2*k+1,center=True).min().values==L
    lh=pd.Series(np.where(np.r_[np.zeros(k,bool),sh[:-k]],np.r_[np.full(k,np.nan),H[:-k]],np.nan)).ffill().values
    ll=pd.Series(np.where(np.r_[np.zeros(k,bool),sl_[:-k]],np.r_[np.full(k,np.nan),L[:-k]],np.nan)).ffill().values
    TR[f'swing{k}_rompe']=sgn((C>lh)&(prevC<=lh),(C<ll)&(prevC>=ll))
ib=(np.r_[False,(H[1:]<H[:-1])&(L[1:]>L[:-1])]); ibh=np.where(ib,H,np.nan); ibl=np.where(ib,L,np.nan)
ibh=np.r_[np.nan,ibh[:-1]]; ibl=np.r_[np.nan,ibl[:-1]]
TR['insidebar_rompe']=sgn(C>ibh,C<ibl)
asia=m[hour<7].groupby(day[hour<7]).agg(ah=('high','max'),al=('low','min'))
AH=asia.ah.reindex(day).values; AL=asia.al.reindex(day).values; lw=(hour>=7)&(hour<16)
TR['asia_rompe']=sgn(lw&(C>AH)&(prevC<=AH),lw&(C<AL)&(prevC>=AL))
FI={'nenhum':None,'H4':'h4','H1':'h1','corpo':'body','sessao07_17':'sess','vol_alta':'vol','H4+H1':('h4','h1'),'H4+corpo':('h4','body'),'H1+corpo':('h1','body'),'H4+sessao':('h4','sess'),'H4+vol':('h4','vol')}
def fmask(names,d):
    ok=np.ones(n,bool)
    if names is None: return ok
    if isinstance(names,str): names=(names,)
    for nm in names:
        if nm=='h4': ok&=(h4T==d)
        elif nm=='h1': ok&=(h1T==d)
        elif nm=='body': ok&=(d*body>0.5)
        elif nm=='sess': ok&=(hour>=7)&(hour<17)
        elif nm=='vol': ok&=(atr_rk>0.5)
    return ok
@numba.njit
def engine(sig,O,H,L,C,sl,tp1,trail,cost,hold):
    n=len(sig); ent=np.empty(n,np.int64); pnl=np.empty(n); k=0; i=0
    while i<n-2:
        d=sig[i]
        if d==0: i+=1; continue
        e=i+1; en=O[e]; s=en-d*sl; best=en; hit=False; r=0.0; done=False; j=e
        while j<min(e+hold,n):
            if (d==1 and L[j]<=s) or (d==-1 and H[j]>=s): r=d*(s-en); done=True; break
            if not hit and ((d==1 and H[j]>=en+d*tp1) or (d==-1 and L[j]<=en+d*tp1)):
                if trail==0.0: r=tp1; done=True; break
                hit=True
                if (en-s)*d>0: s=en
            if d==1: best=max(best,H[j])
            else: best=min(best,L[j])
            if hit:
                ns=best-d*trail
                if (ns-s)*d>0: s=ns
            j+=1
        if not done: j=min(j,n-1); r=d*(C[j]-en)
        ent[k]=e; pnl[k]=r-cost; k+=1; i=j+1
    return ent[:k],pnl[:k]
EX=[(sl,tp,trl) for sl in (8.,11.,15.,20.) for tp in (11.,16.,22.,33.) for trl in (0.,11.)]
yr=T.year.values
def evaluate(sig):
    out=[]
    for sl,tp,trl in EX:
        e,p=engine(sig,O,H,L,C,sl,tp,trl,0.40,192)
        y=yr[e]; tr_=p[y<=2022]; va=p[y==2023]; te=p[y>=2024]
        pf=lambda v:(v[v>0].sum()/max(1e-9,-v[v<0].sum())) if len(v) else 0
        out.append((sl,tp,trl,len(p),len(tr_),tr_.sum(),pf(tr_),va.sum(),pf(va),te.sum(),pf(te),len(te)))
    return out
rows=[]; rng=np.random.default_rng(7)
for tn,tsig in TR.items():
    for inv in (1,-1):
        base=(tsig*inv).astype(np.int8)
        for fn,f in FI.items():
            sig=np.where(((base==1)&fmask(f,1))|((base==-1)&fmask(f,-1)),base,0).astype(np.int8)
            if (sig!=0).sum()<300: continue
            for r_ in evaluate(sig): rows.append(('REAL',tn,'segue' if inv==1 else 'inverso',fn)+r_)
            # controle: mesmos numero de sinais em barras aleatorias, direcao aleatoria
            ctrl=np.zeros(n,np.int8); idx=rng.choice(n-200,(sig!=0).sum(),replace=False); ctrl[idx]=rng.choice([-1,1],len(idx))
            for r_ in evaluate(ctrl): rows.append(('CONTROLE',tn,'segue' if inv==1 else 'inverso',fn)+r_)
cols=['tipo','gatilho','direcao','filtro','sl','tp','trail','n','n_tr','usd_tr','pf_tr','usd_va','pf_va','usd_te','pf_te','n_te']
df=pd.DataFrame(rows,columns=cols); df.to_pickle('mass.pkl')
print('tempo',round(time.time()-t0),'s; combinacoes REAL',(df.tipo=='REAL').sum(),'CONTROLE',(df.tipo=='CONTROLE').sum())
sel=lambda d:d[(d.n_tr>=150)&(d.pf_tr>=1.2)&(d.usd_va>0)&(d.pf_va>=1.1)]
for t in ('REAL','CONTROLE'):
    x=sel(df[df.tipo==t]); print(t,'passaram treino+validacao:',len(x),'| destes, positivos no teste 24-26:',(x.usd_te>0).sum(),f'({(x.usd_te>0).mean()*100:.0f}%)' if len(x) else '')
