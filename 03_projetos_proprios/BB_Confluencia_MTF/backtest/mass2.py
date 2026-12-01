import numpy as np, pandas as pd, numba, time, itertools
src=open('mass.py').read()
exec(src.split("\nFI={")[0])                         # dados, indicadores e gatilhos TR antigos
t0=time.time()
V=m1.volume.resample('15min',label='left',closed='left').sum().reindex(T).values.astype(float)
avg10=pd.Series(V).rolling(10).mean().shift(1).values
vec2=V>=2*avg10; vec15=V>=1.5*avg10
vr=V*(H-L); climax=vr>=pd.Series(vr).rolling(10).max().shift(1).values
TR['vetor2_segue']=sgn(vec2&(body>0.3),vec2&(body<-0.3))
TR['vetor15_segue']=sgn(vec15&(body>0.3),vec15&(body<-0.3))
TR['climax_segue']=sgn(climax&(body>0.3),climax&(body<-0.3))
TR['vetor2_fecha_fora_BB']=sgn(vec2&(C>M15.up.values),vec2&(C<M15.lo.values))
TR['vetor2_3TF']=sgn((TR['3TF_toque10']==1)&vec15,(TR['3TF_toque10']==-1)&vec15)
# estrutura: swings confirmados (k velas depois), BOS e CHoCH
for k in (3,5,10):
    sh=pd.Series(H).rolling(2*k+1,center=True).max().values==H; sl_=pd.Series(L).rolling(2*k+1,center=True).min().values==L
    ch=cl=ph=pl=np.nan; LH=np.full(n,np.nan);LL=LH.copy();PH=LH.copy();PL=LH.copy()
    for i in range(n):
        j=i-k
        if j>=0 and sh[j]: ph,ch=ch,H[j]
        if j>=0 and sl_[j]: pl,cl=cl,L[j]
        LH[i],LL[i],PH[i],PL[i]=ch,cl,ph,pl
    bu=(C>LH)&(prevC<=LH); bd=(C<LL)&(prevC>=LL)
    upS=(LL>PL)&(LH>PH); dnS=(LL<PL)&(LH<PH)
    TR[f'BOS_k{k}']=sgn(bu&upS,bd&dnS)                 # quebra a favor da estrutura
    TR[f'CHoCH_k{k}']=sgn(bu&dnS,bd&upS)               # quebra contra a estrutura (virada)
    TR[f'BOS_vetor_k{k}']=sgn(bu&upS&vec15,bd&dnS&vec15)
    TR[f'quebra_vetor_k{k}']=sgn(bu&vec15,bd&vec15)
    # reteste: nivel rompido nas ultimas 12 velas, preco volta nele e fecha a favor
    lvu=pd.Series(np.where(bu,LH,np.nan)).ffill(limit=12).values; lvd=pd.Series(np.where(bd,LL,np.nan)).ffill(limit=12).values
    TR[f'reteste_k{k}']=sgn(~bu&(L<=lvu)&(C>lvu)&(C>O),~bd&(H>=lvd)&(C<lvd)&(C<O))
# FVG
fb=np.r_[False,False,L[2:]>H[:-2]]; fs=np.r_[False,False,H[2:]<L[:-2]]
TR['fvg_forma']=sgn(fb,fs)
TR['fvg_vetor']=sgn(fb&vec15,fs&vec15)
top=pd.Series(np.where(fb,L,np.nan)).ffill(limit=20).values; bot=pd.Series(np.where(fb,np.r_[np.nan,np.nan,H[:-2]],np.nan)).ffill(limit=20).values
tops=pd.Series(np.where(fs,np.r_[np.nan,np.nan,L[:-2]],np.nan)).ffill(limit=20).values; bots=pd.Series(np.where(fs,H,np.nan)).ffill(limit=20).values
TR['fvg_retorno']=sgn(~fb&(L<=top)&(C>bot)&(C>O),~fs&(H>=bots)&(C<tops)&(C<O))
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
df.to_pickle('mass2.pkl')
print('TOTAL REAL',(df.tipo=='REAL').sum(),'CONTROLE',(df.tipo=='CONTROLE').sum(),'tempo',round(time.time()-t0),'s')
sel=lambda d:d[(d.n_tr>=150)&(d.pf_tr>=1.2)&(d.usd_va>0)&(d.pf_va>=1.1)]
for t in ('REAL','CONTROLE'):
    x=sel(df[df.tipo==t]); print(t,'passaram treino+validacao',len(x),'| positivos no intocado',(x.usd_te>0).sum(),f'({(x.usd_te>0).mean()*100:.0f}%)')
