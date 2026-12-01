import numpy as np, pandas as pd, numba, time, itertools
src=open('mass2.py').read()
exec(src.split("\nprint('gatilhos'")[0])
def cross(a,b):
    x=np.sign(a-b); xp=np.r_[0,x[:-1]]; return (x==1)&(xp==-1),(x==-1)&(xp==1)
def sma(x,k): return pd.Series(x).rolling(k).mean().values
# MACD
mac=ema(C,12)-ema(C,26); sg=ema(mac,9); u,dn=cross(mac,sg); TR['MACD_cruza']=sgn(u,dn)
TR['MACD_cruza_zero']=sgn(*cross(mac,np.zeros(n)))
# Estocastico 14,3,3
ll=pd.Series(L).rolling(14).min().values; hh=pd.Series(H).rolling(14).max().values
k_=sma(100*(C-ll)/np.maximum(hh-ll,1e-9),3); d__=sma(k_,3); u,dn=cross(k_,d__)
TR['estocastico_20_80']=sgn(u&(k_<20),dn&(k_>80))
# CCI 20
tp_=(H+L+C)/3; md=pd.Series(tp_).rolling(20).apply(lambda v:np.abs(v-v.mean()).mean(),raw=True).values
cci=(tp_-sma(tp_,20))/(0.015*np.maximum(md,1e-9)); cp=np.r_[0,cci[:-1]]
TR['CCI_100']=sgn((cci>100)&(cp<=100),(cci<-100)&(cp>=-100)); TR['CCI_volta_extremo']=sgn((cci>-100)&(cp<=-100),(cci<100)&(cp>=100))
# Williams %R
wr=-100*(hh-C)/np.maximum(hh-ll,1e-9); wp=np.r_[-50,wr[:-1]]
TR['williams_volta']=sgn((wr>-80)&(wp<=-80),(wr<-20)&(wp>=-20))
# ADX/DMI 14
upm=np.r_[0,H[1:]-H[:-1]]; dnm=np.r_[0,L[:-1]-L[1:]]
pdm=np.where((upm>dnm)&(upm>0),upm,0); ndm=np.where((dnm>upm)&(dnm>0),dnm,0)
atrw=pd.Series(tr).ewm(alpha=1/14).mean().values
pdi=100*pd.Series(pdm).ewm(alpha=1/14).mean().values/atrw; ndi=100*pd.Series(ndm).ewm(alpha=1/14).mean().values/atrw
dx=100*np.abs(pdi-ndi)/np.maximum(pdi+ndi,1e-9); adx=pd.Series(dx).ewm(alpha=1/14).mean().values
u,dn=cross(pdi,ndi); TR['DMI_cruza_ADX20']=sgn(u&(adx>20),dn&(adx>20))
# Supertrend 10,3
hl2=(H+L)/2; at10=pd.Series(tr).rolling(10).mean().values
@numba.njit
def supert(hl2,at,C,mult):
    n=len(C); dirn=np.ones(n); ub=np.zeros(n); lb=np.zeros(n)
    for i in range(1,n):
        bu=hl2[i]+mult*at[i]; bl=hl2[i]-mult*at[i]
        ub[i]=bu if (bu<ub[i-1] or C[i-1]>ub[i-1]) else ub[i-1]
        lb[i]=bl if (bl>lb[i-1] or C[i-1]<lb[i-1]) else lb[i-1]
        if dirn[i-1]==-1 and C[i]>ub[i-1]: dirn[i]=1
        elif dirn[i-1]==1 and C[i]<lb[i-1]: dirn[i]=-1
        else: dirn[i]=dirn[i-1]
    return dirn
st=supert(np.nan_to_num(hl2),np.nan_to_num(at10),C,3.0); stp=np.r_[0,st[:-1]]
TR['supertrend_vira']=sgn((st==1)&(stp==-1),(st==-1)&(stp==1))
# Ichimoku: cruzamento tenkan/kijun acima/abaixo da nuvem
tk=(pd.Series(H).rolling(9).max()+pd.Series(L).rolling(9).min()).values/2; kj=(pd.Series(H).rolling(26).max()+pd.Series(L).rolling(26).min()).values/2
sa=pd.Series((tk+kj)/2).shift(26).values; sb=pd.Series((pd.Series(H).rolling(52).max()+pd.Series(L).rolling(52).min()).values/2).shift(26).values
u,dn=cross(tk,kj); TR['ichimoku_TK_nuvem']=sgn(u&(C>np.fmax(sa,sb)),dn&(C<np.fmin(sa,sb)))
TR['ichimoku_rompe_nuvem']=sgn((C>np.fmax(sa,sb))&(prevC<=np.r_[np.nan,np.fmax(sa,sb)[:-1]]),(C<np.fmin(sa,sb))&(prevC>=np.r_[np.nan,np.fmin(sa,sb)[:-1]]))
# Keltner 20, 2xATR
kmid=ema(C,20); kup=kmid+2*ATR; klo=kmid-2*ATR
TR['keltner_fecha_fora']=sgn((C>kup)&(prevC<=np.r_[np.nan,kup[:-1]]),(C<klo)&(prevC>=np.r_[np.nan,klo[:-1]]))
sq=(M15.up.values<kup)&(M15.lo.values>klo); sqp=np.r_[False,sq[:-1]]
TR['squeeze_TTM_solta']=sgn(sqp&~sq&(C>kmid),sqp&~sq&(C<kmid))
# Parabolic SAR
@numba.njit
def psar(H,L,af0,afm):
    n=len(H); s=np.zeros(n); up=True; ep=H[0]; af=af0; s[0]=L[0]; dirn=np.ones(n)
    for i in range(1,n):
        s[i]=s[i-1]+af*(ep-s[i-1])
        if up:
            if L[i]<s[i]: up=False; s[i]=ep; ep=L[i]; af=af0
            else:
                if H[i]>ep: ep=H[i]; af=min(af+af0,afm)
        else:
            if H[i]>s[i]: up=True; s[i]=ep; ep=H[i]; af=af0
            else:
                if L[i]<ep: ep=L[i]; af=min(af+af0,afm)
        dirn[i]=1 if up else -1
    return dirn
ps=psar(H,L,0.02,0.2); pp=np.r_[0,ps[:-1]]; TR['parabolic_SAR_vira']=sgn((ps==1)&(pp==-1),(ps==-1)&(pp==1))
# VWAP diario (volume de ticks)
pv=pd.Series(tp_*V).groupby(day).cumsum().values; vv=pd.Series(V).groupby(day).cumsum().values; vw=pv/np.maximum(vv,1e-9)
TR['VWAP_cruza']=sgn((C>vw)&(prevC<=np.r_[np.nan,vw[:-1]]),(C<vw)&(prevC>=np.r_[np.nan,vw[:-1]]))
TR['VWAP_toque_volta']=sgn((L<=vw)&(C>vw)&(C>O),(H>=vw)&(C<vw)&(C<O))
# Heikin Ashi: virada de cor
hc=(O+H+L+C)/4; ho=np.zeros(n); ho[0]=O[0]
for i in range(1,n): ho[i]=(ho[i-1]+hc[i-1])/2
hcol=np.sign(hc-ho); hp=np.r_[0,hcol[:-1]]; TR['heikin_ashi_vira']=sgn((hcol==1)&(hp==-1),(hcol==-1)&(hp==1))
# Padroes de vela
Op,Cp=np.r_[np.nan,O[:-1]],np.r_[np.nan,C[:-1]]
TR['engolfo']=sgn((Cp<Op)&(C>O)&(C>=Op)&(O<=Cp),(Cp>Op)&(C<O)&(C<=Op)&(O>=Cp))
rg=np.maximum(H-L,1e-9); lwk=(np.minimum(O,C)-L)/rg; uwk=(H-np.maximum(O,C))/rg
TR['pin_bar']=sgn((lwk>0.6)&(rg>ATR),(uwk>0.6)&(rg>ATR))
# Pivots classicos diarios
dd2=m.groupby(day).agg(h=('high','max'),l=('low','min'),c=('close','last'))
P_=((dd2.h+dd2.l+dd2.c)/3).shift(1).reindex(day).values; R1=2*P_-PDL; S1=2*P_-PDH
TR['pivot_P_cruza']=sgn((C>P_)&(prevC<=P_),(C<P_)&(prevC>=P_))
TR['pivot_S1R1_rejeita']=sgn((L<=S1)&(C>S1),(H>=R1)&(C<R1))
# Fibonacci 61,8 da perna do dia anterior
fu=PDH-0.618*(PDH-PDL); TR['fibo618_dia_ant']=sgn((L<=fu)&(C>fu)&(C>O),(H>=PDL+0.618*(PDH-PDL))&(C<PDL+0.618*(PDH-PDL))&(C<O))
# Liquidity sweep: fura maxima/minima do dia anterior e fecha de volta
TR['sweep_liquidez_dia_ant']=sgn((L<PDL)&(C>PDL),(H>PDH)&(C<PDH))
TR['sweep_liquidez_asia']=sgn(lw&(L<AL)&(C>AL),lw&(H>AH)&(C<AH))
# Order block: ultima vela contraria antes de um movimento forte (>2 ATR em 3 velas); entrada ao voltar na zona
mvp=pd.Series(C).shift(-0).values-pd.Series(C).shift(3).values
obu=pd.Series(np.where((mvp>2*ATR)&(np.r_[np.nan,np.nan,np.nan,(C<O)[:-3]]==1),np.r_[np.nan,np.nan,np.nan,H[:-3]],np.nan)).shift(0).ffill(limit=30).values
obd=pd.Series(np.where((mvp<-2*ATR)&(np.r_[np.nan,np.nan,np.nan,(C>O)[:-3]]==1),np.r_[np.nan,np.nan,np.nan,L[:-3]],np.nan)).ffill(limit=30).values
TR['order_block_retorno']=sgn((L<=obu)&(C>obu),(H>=obd)&(C<obd))
# Turtle 55 e ORB NY (13:30 UTC)
dh55=pd.Series(H).rolling(55).max().shift(1).values; dl55=pd.Series(L).rolling(55).min().shift(1).values
TR['turtle55']=sgn((C>dh55)&(prevC<=dh55),(C<dl55)&(prevC>=dl55))
nyh=pd.Series(np.where((hour==13)&(minute==30),H,np.nan)).groupby(day).transform('max').values
nyl=pd.Series(np.where((hour==13)&(minute==30),L,np.nan)).groupby(day).transform('max').values
wny=(hour>=14)&(hour<18); TR['ORB_NY']=sgn(wny&(C>nyh)&(prevC<=nyh),wny&(C<nyl)&(prevC>=nyl))
# Squeeze de Bollinger (largura minima de 100) e rompe
bw=(M15.up.values-M15.lo.values); bmin=pd.Series(bw).rolling(100).min().shift(1).values
TR['BB_squeeze_rompe']=sgn((np.r_[np.nan,bw[:-1]]<=1.1*np.r_[np.nan,bmin[:-1]])&(C>M15.up.values),(np.r_[np.nan,bw[:-1]]<=1.1*np.r_[np.nan,bmin[:-1]])&(C<M15.lo.values))
# Topo/fundo duplo (swing5): duas minimas a ate 0,3 ATR e rompe o pico do meio
k=5; sh=pd.Series(H).rolling(11,center=True).max().values==H; sl5=pd.Series(L).rolling(11,center=True).min().values==L
cl=pl=ch=ph=np.nan; mh=np.nan; DB=np.zeros(n,bool); DT=np.zeros(n,bool); mid_h=np.nan; mid_l=np.nan
for i in range(n):
    j=i-k
    if j>=0 and sh[j]: ph,ch=ch,H[j]; mid_h=H[j]
    if j>=0 and sl5[j]: pl,cl=cl,L[j]; mid_l=L[j]
    if not np.isnan(pl) and abs(cl-pl)<0.3*(ATR[i] if not np.isnan(ATR[i]) else 1e9) and C[i]>ch and prevC[i]<=ch: DB[i]=True
    if not np.isnan(ph) and abs(ch-ph)<0.3*(ATR[i] if not np.isnan(ATR[i]) else 1e9) and C[i]<cl and prevC[i]>=cl: DT[i]=True
TR['fundo_topo_duplo']=sgn(DB,DT)
# Medias: preco cruza EMA200, ribbon 8/21/55 alinhado
TR['cruza_EMA200']=sgn(*cross(C,ema(C,200)))
e8,e21,e55=ema(C,8),ema(C,21),ema(C,55); al=(e8>e21)&(e21>e55); ad=(e8<e21)&(e21<e55)
TR['ribbon_alinha']=sgn(al&~np.r_[False,al[:-1]],ad&~np.r_[False,ad[:-1]])
print('gatilhos',len(TR),'prep',round(time.time()-t0),'s',flush=True)
BF={'h4':lambda d:h4T==d,'h1':lambda d:h1T==d,'corpo':lambda d:d*body>0.5,'sessao':lambda d:(hour>=7)&(hour<17),
    'vol_alta':lambda d:atr_rk>0.5,'vol_baixa':lambda d:atr_rk<=0.5,'rsi':lambda d:np.where(d==1,RSI>50,RSI<50),'vetor':lambda d:vec15,'ny':lambda d:(hour>=12)&(hour<20)}
FIL=[()]+[(a,) for a in BF]+list(itertools.combinations(BF,2))
EX=np.array([(sl,tp,trl) for sl in (5.,8.,11.,15.,20.,30.) for tp in (7.,11.,16.,22.,33.,45.,60.) for trl in (0.,8.,11.,15.)])
yr=T.year.values.astype(np.int64)
@numba.njit
def evalall(sig,O,H,L,C,yr,EX,cost,hold):
    n=len(sig); R=np.zeros((len(EX),8))
    for x in range(len(EX)):
        sl=EX[x,0];tp1=EX[x,1];trail=EX[x,2]
        gp=np.zeros(3);gl=np.zeros(3);cnt=np.zeros(3);i=0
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
            if not done:
                j=min(j,n-1); r=d*(C[j]-en)
            r-=cost; y=yr[e]; p=0 if y<=2022 else (1 if y==2023 else 2)
            cnt[p]+=1
            if r>0: gp[p]+=r
            else: gl[p]-=r
            i=j+1
        R[x,0]=cnt[0];R[x,1]=gp[0]-gl[0];R[x,2]=gp[0]/max(gl[0],1e-9)
        R[x,3]=gp[1]-gl[1];R[x,4]=gp[1]/max(gl[1],1e-9);R[x,5]=gp[2]-gl[2];R[x,6]=gp[2]/max(gl[2],1e-9);R[x,7]=cnt[2]
    return R
rng=np.random.default_rng(11); meta=[]; res=[]; done_=0
for tn,tsig in TR.items():
    for inv in (1,-1):
        base=(tsig*inv).astype(np.int8)
        for f in FIL:
            mb=np.ones(n,bool); ms=np.ones(n,bool)
            for nm in f: mb&=BF[nm](1); ms&=BF[nm](-1)
            sig=np.where(((base==1)&mb)|((base==-1)&ms),base,0).astype(np.int8)
            k=int((sig!=0).sum())
            if k<300: continue
            ctrl=np.zeros(n,np.int8); idx=rng.choice(n-200,k,replace=False); ctrl[idx]=rng.choice(np.array([-1,1],np.int8),k)
            for tipo,s_ in (('REAL',sig),('CONTROLE',ctrl)):
                R=evalall(s_,O,H,L,C,yr,EX,0.40,192); res.append(R); meta.append((tipo,tn,inv,'+'.join(f) or 'nenhum'))
            done_+=len(EX)
    print(tn,'combinacoes reais ate agora',done_,round(time.time()-t0),'s',flush=True)
R=np.concatenate(res); M=np.repeat(np.array(meta,dtype=object),len(EX),axis=0); E=np.tile(EX,(len(meta),1))
df=pd.DataFrame({'tipo':M[:,0],'gatilho':M[:,1],'direcao':np.where(M[:,2]==1,'segue','inverso'),'filtro':M[:,3],'sl':E[:,0],'tp':E[:,1],'trail':E[:,2],
 'n_tr':R[:,0],'usd_tr':R[:,1],'pf_tr':R[:,2],'usd_va':R[:,3],'pf_va':R[:,4],'usd_te':R[:,5],'pf_te':R[:,6],'n_te':R[:,7]})
df.to_pickle('mass3.pkl')
print('TOTAL REAL',(df.tipo=='REAL').sum(),'CONTROLE',(df.tipo=='CONTROLE').sum(),'tempo',round(time.time()-t0),'s')
sel=lambda d:d[(d.n_tr>=150)&(d.pf_tr>=1.2)&(d.usd_va>0)&(d.pf_va>=1.1)]
for t in ('REAL','CONTROLE'):
    x=sel(df[df.tipo==t]); print(t,'passaram treino+validacao',len(x),'| positivos no intocado',(x.usd_te>0).sum(),f'({(x.usd_te>0).mean()*100:.0f}%)')
