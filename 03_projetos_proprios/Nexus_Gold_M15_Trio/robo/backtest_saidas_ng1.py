exec(open('port3.py').read().split("\nfor k,(s,sl,a,b)")[0])
import numba, itertools
@numba.njit
def eng(sig,O,H,L,C,A,slp,sla,mode,p1,p2,p3,p4,hold,cost):
    # mode 0: NG1 (alvo1 p1 pts -> BE -> trail p2 pts)
    # mode 1: Hull (trava max(p3*R, p4*fav) apos p1 R; trail p2*ATR apos 1.5R)
    n=len(C); E=np.empty(n,np.int64); P=np.empty(n); k=0; i=0
    while i<n-2:
        d=sig[i]
        if d==0: i+=1; continue
        e=i+1; en=O[e]; dist=slp if slp>0 else sla*A[i]
        s=en-d*dist; best=en; hit=False; r=0.0; done=False; j=e
        while j<min(e+hold,n):
            if (d==1 and L[j]<=s) or (d==-1 and H[j]>=s): r=d*(s-en); done=True; break
            best=max(best,H[j]) if d==1 else min(best,L[j]); fav=d*(best-en); ns=s
            if mode==0:
                if fav>=p1: ns=best-d*p2; ns=max(ns,en) if d==1 else min(ns,en)
            else:
                if fav>=p1*dist:
                    lk=max(p3*dist,p4*fav); b=en+d*lk; ns=b
                if fav>=1.5*dist:
                    t=best-d*p2*A[j]
                    ns=max(ns,t) if d==1 else min(ns,t)
            if (d==1 and ns>s) or (d==-1 and ns<s): s=ns
            j+=1
        if not done:
            j=min(j,n-1); r=d*(C[j]-en)
        E[k]=e; P[k]=r-cost; k+=1; i=j+1
    return E[:k],P[:k]
yr=T.year.values; A=np.nan_to_num(ATR)
def rep(lab,E,P):
    y=yr[E]; x=pd.Series(P,index=T[E]); eq=x.cumsum(); ys=x.groupby(x.index.year).sum()
    m=min(pf(P[y<=2022]),pf(P[y==2023]),pf(P[y>=2024]))
    return (m,f"  {lab:48s} op/mes {len(P)/83:4.1f} {(P>0).mean()*100:3.0f}% | PF {pf(P[y<=2022]):.2f}/{pf(P[y==2023]):.2f}/{pf(P[y>=2024]):.2f} | total ${P.sum():+5.0f} queda ${(eq.cummax()-eq).max():4.0f} anos+ {(ys>0).sum()}/7")
res=[]
E,P=eng(s1,O,H,L,C,A,11.,0.,0,16.,11.,0.,0.,192,0.40); res.append(rep('ATUAL NG1: SL1100 alvo1 1600 movel 1100',E,P))
for sl,a1,mv in itertools.product((8.,11.,15.),(11.,16.,22.),(8.,11.,15.)):
    E,P=eng(s1,O,H,L,C,A,sl,0.,0,a1,mv,0.,0.,192,0.40); res.append(rep(f'NG1 SL{int(sl*100)} alvo1 {int(a1*100)} movel {int(mv*100)}',E,P))
for sl in (8.,11.,15.):
  for be,lock,tr in itertools.product((0.7,1.0),(0.3,0.4,0.5),(1.5,2.0,3.0)):
    E,P=eng(s1,O,H,L,C,A,sl,0.,1,be,tr,0.3,lock,192,0.40); res.append(rep(f'HULL SL{int(sl*100)} trava {lock:.0%} apos {be}R trail {tr}ATR',E,P))
for sla in (1.0,1.5,2.0):
  for lock,tr in itertools.product((0.4,),(2.0,3.0)):
    E,P=eng(s1,O,H,L,C,A,0.,sla,1,1.0,tr,0.3,lock,192,0.40); res.append(rep(f'HULL SL {sla}ATR trava {lock:.0%} trail {tr}ATR',E,P))
res.sort(key=lambda r:-r[0])
print(res[[r[1] for r in res].index([r for r in res if 'ATUAL' in r[1]][0][1])][1].replace('  ','> ',1))
for m,l in res[:15]: print(l)
