exec(open('/home/user/Indicadores-/03_projetos_proprios/Nexus_Gold_M15_Trio/robo/backtest_saidas_ng1.py').read().split("res=[]")[0])
import itertools
def sig(tol,slope,h4,f):
    tl=lambda df:(df.up.values-df.lo.values)*tol
    nU=(H>=M15.up.values-tl(M15))&(H>=M30.up.values-tl(M30))&(H>=H1.up.values-tl(H1))
    nL=(L<=M15.lo.values+tl(M15))&(L<=M30.lo.values+tl(M30))&(L<=H1.lo.values+tl(H1))
    hs=H1.mid.values-pd.Series(H1.mid.values).shift(slope).values
    s=np.zeros(n,int); s[nU&~nL&(C<M15.up.values)&(hs>0)]=1; s[nL&~nU&(C>M15.lo.values)&(hs<0)]=-1
    if h4: s=np.where(h4T==s,s,0)
    if f=='forte': s=np.where(s*body>0.5,s,0)
    return s
res=[]
for tol,sl_,h4,f in itertools.product((0.05,0.10,0.15,0.20,0.30),(8,16,32),(True,False),(None,'forte')):
    s=sig(tol,sl_,h4,f)
    for SL,a1,mv in itertools.product((11.,15.),(16.,22.,30.),(11.,15.,20.)):
        E,P=eng(s,O,H,L,C,A,SL,0.,0,a1,mv,0.,0.,192,0.40)
        if len(P)<150: continue
        res.append(rep(f'tol{int(tol*100)} incl{sl_} H4{int(h4)} {f} SL{int(SL*100)} a{int(a1*100)} m{int(mv*100)}',E,P)+(P.sum(),))
base=[r for r in res if r[1].strip().startswith('tol10 incl16 H41 None SL1100 a1600 m1100')]
print('BASE',base[0][1])
print('--- melhor pelo pior periodo (robustez) com lucro>base')
b=base[0][2]
for r in sorted([r for r in res if r[2]>b],key=lambda r:-r[0])[:15]: print(r[1])
print('--- maior lucro com pior periodo PF>=1.15')
for r in sorted([r for r in res if r[0]>=1.15],key=lambda r:-r[2])[:12]: print(r[1])
