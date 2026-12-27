import pandas as pd, numpy as np
R='/home/user/Indicadores-/03_projetos_proprios/Nexus_Gold_M15_Trio/robo/'
exec(open(R+'backtest_ng1_mais_ema55.py').read().replace('backtest_recuo_ema55.py',R+'backtest_recuo_ema55.py').split("\nS={}")[0])
M=dict(O=O,H=H,L=L,C=C,A=A,T=T.copy(),s1=s1.copy(),s55=sig.copy(),h4T=h4T.copy())
d=pd.read_csv('data/big.csv',parse_dates=['datetime'],index_col='datetime')
src=open(R+'backtest_ema55_h1_h4.py').read()
exec(src[src.index("def bars"):src.index("for tf,ftf")])
tf,ftf='1h','4h'; exec(src[src.index("    m=bars(tf)"):src.index("    yr=T.year")].replace('\n    ','\n')[4:])
TH,sH=T.copy(),sig.copy()
O,H,L,C,A,T,h4T=[M[k] for k in ('O','H','L','C','A','T','h4T')]; n=len(C)
Hs=pd.Series(H); Ls=pd.Series(L)
def f4(s): s=s.astype(np.int64); s[(s!=0)&(s!=h4T)]=0; return s
N=48; hh=Hs.rolling(N).max().shift(1).values; ll=Ls.rolling(N).min().shift(1).values
ih=Hs.rolling(N).apply(np.argmax,raw=True).shift(1).values; il=Ls.rolling(N).apply(np.argmin,raw=True).shift(1).values
up=ih>il; leg=hh-ll; ok=leg>4*A; lvb=hh-.382*leg; lvs=ll+.382*leg
s=np.zeros(n); s[ok&up&(L<=lvb)&(C>lvb)&(L>ll)]=1; s[ok&~up&(H>=lvs)&(C<lvs)&(H<hh)]=-1; sF=f4(s)
N=96; hh=Hs.rolling(N).max().shift(1).values; ll=Ls.rolling(N).min().shift(1).values
s=np.zeros(n); s[C>hh]=1; s[C<ll]=-1; s[np.roll(s,1)==s]=0; sD=f4(s)
# H1 -> barra M15 que fecha junto com a vela H1
sC=np.zeros(n,np.int64); pos=pd.Index(T).get_indexer(pd.DatetimeIndex(TH[sH!=0])+pd.Timedelta(minutes=45)); m=pos>=0; sC[pos[m]]=sH[sH!=0][m]
ST=[('NG1',M['s1'],11,22,11,192),('EMA55',M['s55'],11,22,11,192),('H1',sC,22,44,22,768),('FIBO',sF,11,22,11,192),('DON',sD,15,22,15,192)]
def trade(i,dd,sl,a1,mv,hold):
    e=i+1; en=O[e]; st=en-dd*sl; best=en; be=False
    for j in range(e,min(e+hold,n)):
        if (dd>0 and L[j]<=st) or (dd<0 and H[j]>=st): return j,dd*(st-en)-0.4
        best=max(best,H[j]) if dd>0 else min(best,L[j])
        if dd*(best-en)>=a1: be=True
        if be:
            ns=best-dd*mv; ns=max(ns,en) if dd>0 else min(ns,en); st=max(st,ns) if dd>0 else min(st,ns)
    j=min(e+hold,n)-1; return j,dd*(C[j]-en)-0.4
def show(lab,P,Ti):
    x=pd.Series(P,index=T[Ti]).sort_index(); eq=x.cumsum(); q=(eq.cummax()-eq).max(); y=x.groupby(x.index.year).sum()
    print(f'{lab:34s} ops {len(x):5d} lucro ${x.sum():+6.0f} queda ${q:4.0f} lucro/queda {x.sum()/q:4.1f} anos+ {(y>0).sum()}/{len(y)} pior ano ${y.min():+.0f}')
    return x
# independente (como hoje: 1 por estrategia)
allP=[];allT=[]
for nm,s,sl,a1,mv,hold in ST:
    i=0;P=[];Ti=[]
    while i<n-2:
        if s[i]==0: i+=1; continue
        j,r=trade(i,s[i],sl,a1,mv,hold); P.append(r); Ti.append(i+1); i=j+1
    show('  so '+nm,P,Ti); allP+=P; allT+=Ti
show('ATUAL: 1 por estrategia (ate 5 juntas)',allP,allT)
# uma por vez no robo inteiro
for ordem in (['NG1','H1','EMA55','FIBO','DON'],['NG1','DON','FIBO','EMA55','H1']):
    od=[x for o in ordem for x in ST if x[0]==o]
    i=0;P=[];Ti=[];cnt={}
    while i<n-2:
        for nm,s,sl,a1,mv,hold in od:
            if s[i]!=0:
                j,r=trade(i,s[i],sl,a1,mv,hold); P.append(r); Ti.append(i+1); cnt[nm]=cnt.get(nm,0)+1; i=j; break
        i+=1
    show('UMA POR VEZ prioridade '+'>'.join(ordem),P,Ti); print('     ',cnt)
# limite de K posicoes simultaneas (1 por estrategia, no maximo K no total)
for K in (2,3):
    busy={nm:-1 for nm,*_ in ST}; ends=[]; P=[];Ti=[]
    for i in range(n-2):
        for nm,s,sl,a1,mv,hold in ST:
            if s[i]==0 or busy[nm]>=i: continue
            if sum(1 for v in busy.values() if v>=i)>=K: break
            j,r=trade(i,s[i],sl,a1,mv,hold); busy[nm]=j; P.append(r); Ti.append(i+1)
    show(f'NO MAXIMO {K} juntas',P,Ti)
