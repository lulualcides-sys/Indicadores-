exec(open('backtest_hull21_lateral.py').read().split("\nF={")[0])
import itertools
o_=np.roll(hull,1); bd=(C-O)/np.maximum(H-L,1e-8)
sb=(hull>o_)&(C>hull)&(L<hull)&(C>ema)&(bd>0.15); ss=(hull<o_)&(C<hull)&(H>hull)&(C<ema)&(bd<-0.15)
base=np.zeros(n,np.int64); base[sb]=1; base[ss]=-1; base[:240]=0
@numba.njit
def eng(sig,O,H,L,C,slp,a1,mv,hold,cost):
    n=len(C); E=np.empty(n,np.int64); P=np.empty(n); k=0; i=0
    while i<n-2:
        d=sig[i]
        if d==0: i+=1; continue
        e=i+1; en=O[e]; s=en-d*slp; best=en; r=0.; done=False; j=e
        while j<min(e+hold,n):
            if (d==1 and L[j]<=s) or (d==-1 and H[j]>=s): r=d*(s-en); done=True; break
            best=max(best,H[j]) if d==1 else min(best,L[j])
            if d*(best-en)>=a1:
                ns=best-d*mv; ns=max(ns,en) if d==1 else min(ns,en)
                if (d==1 and ns>s) or (d==-1 and ns<s): s=ns
            j+=1
        if not done: j=min(j,n-1); r=d*(C[j]-en)
        E[k]=e; P[k]=r-cost; k+=1; i=j+1
    return E[:k],P[:k]
res=[]
for ad in (0,25,30,35,40):
  for h4 in (0,1):
    sig=base.copy()
    if ad: sig[adx<ad]=0
    if h4: sig[(sig!=0)&(sig!=np.nan_to_num(h4T))]=0
    for sl,a1,mv in itertools.product((8.,11.,15.),(11.,16.,22.),(8.,11.,15.)):
        E,P=eng(sig,O,H,L,C,sl,a1,mv,288,0.40)
        if len(P)<60: continue
        y=yr[E]; x=pd.Series(P,index=T[E]); eq=x.cumsum(); ys=x.groupby(x.index.year).sum()
        m=min(pf(P[y<=2022]),pf(P[y==2023]),pf(P[y>=2024]))
        res.append((m,f"ADX>={ad:2d} H4{h4} SL{int(sl*100)} a1 {int(a1*100)} mv {int(mv*100)} op/mes {len(P)/83:4.1f} | PF {pf(P[y<=2022]):.2f}/{pf(P[y==2023]):.2f}/{pf(P[y>=2024]):.2f} | total ${P.sum():+5.0f} queda ${(eq.cummax()-eq).max():4.0f} anos+ {(ys>0).sum()}/7"))
res.sort(key=lambda r:-r[0])
for m,l in res[:15]: print(l)
