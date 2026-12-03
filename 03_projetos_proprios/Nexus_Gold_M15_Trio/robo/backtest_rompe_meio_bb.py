exec(open('/home/user/Indicadores-/03_projetos_proprios/Nexus_Gold_M15_Trio/robo/backtest_saidas_ng1.py').read().split("res=[]")[0])
import numba
up=M15.up.values; lo=M15.lo.values; mid=M15.mid.values
@numba.njit
def bt(sig,O,H,L,C,stp,tgt,hold,cost):
    n=len(C); E=np.empty(n,np.int64); P=np.empty(n); k=0; i=0
    while i<n-2:
        d=sig[i]
        if d==0: i+=1; continue
        e=i+1; en=O[e]; s=stp[i]; t=tgt[i]; r=0.0; done=False; j=e
        if d*(t-en)<=0 or d*(en-s)<=0: i+=1; continue
        while j<min(e+hold,n):
            if (d==1 and L[j]<=s) or (d==-1 and H[j]>=s): r=d*(s-en); done=True; break
            if (d==1 and H[j]>=t) or (d==-1 and L[j]<=t): r=d*(t-en); done=True; break
            j+=1
        if not done: j=min(j,n-1); r=d*(C[j]-en)
        E[k]=e; P[k]=r-cost; k+=1; i=j+1
    return E[:k],P[:k]
cp=np.roll(C,1); mp=np.roll(mid,1)
dn=(cp>=mp)&(C<mid); upx=(cp<=mp)&(C>mid)
res=[]
for look in (0,8,16):            # exige toque na banda oposta nas ultimas N velas (topo/fundo)
  if look:
    tu=pd.Series(H>=up).rolling(look).max().values>0; tl=pd.Series(L<=lo).rolling(look).max().values>0
  else: tu=tl=np.ones(n,bool)
  for h4 in (0,1,-1):            # 0 sem filtro, 1 a favor H4, -1 contra H4
    sig=np.zeros(n,np.int64); sig[dn&tu]=-1; sig[upx&tl]=1
    if h4==1: sig[sig!=h4T]=0
    if h4==-1: sig[(sig==h4T)]=0
    for stmode in ('fix1100','topo'):
      if stmode=='fix1100': stp=C-sig*11.0
      else:
        hh=pd.Series(H).rolling(8).max().values; ll=pd.Series(L).rolling(8).min().values
        stp=np.where(sig==-1,hh+0.5,np.where(sig==1,ll-0.5,C))
      for tmode in ('banda','1R'):
        tgt=np.where(sig==-1,lo,up) if tmode=='banda' else C+sig*np.abs(C-stp)
        E,P=bt(sig,O,H,L,C,stp,tgt,96,0.40)
        if len(P)<50: continue
        res.append(rep(f"topo{look:2d} H4{h4:+d} stop {stmode:7s} alvo {tmode}",E,P))
res.sort(key=lambda r:-r[0])
for m,l in res: print(l)
