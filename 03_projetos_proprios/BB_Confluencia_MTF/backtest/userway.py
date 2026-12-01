exec(open('mass.py').read().split("\nTR={}")[0])
@numba.njit
def eng(sig,tgt,O,H,L,C,sl,tpfix,mode,cost,hold,mindist):
    # mode 0: alvo fixo tpfix; mode 1: alvo = banda H1 no sinal (tgt); mode 2: o mais proximo dos dois
    n=len(sig); E=np.empty(n,np.int64); P=np.empty(n); k=0; i=0
    while i<n-2:
        d=sig[i]
        if d==0: i+=1; continue
        e=i+1; en=O[e]
        if mode==0: tp=en+d*tpfix
        elif mode==1: tp=tgt[i]
        else: tp=tgt[i] if abs(tgt[i]-en)<tpfix else en+d*tpfix
        if (tp-en)*d<mindist: i+=1; continue
        s=en-d*sl; r=0.0; done=False; j=e
        while j<min(e+hold,n):
            if (d==1 and L[j]<=s) or (d==-1 and H[j]>=s): r=d*(s-en); done=True; break
            if (d==1 and H[j]>=tp) or (d==-1 and L[j]<=tp): r=d*(tp-en); done=True; break
            j+=1
        if not done:
            j=min(j,n-1); r=d*(C[j]-en)
        E[k]=e; P[k]=r-cost; k+=1; i=j+1
    return E[:k],P[:k]
yr=T.year.values
pf=lambda v:v[v>0].sum()/max(1e-9,-v[v<0].sum())
def rep(lab,sig,tgt,sl,tp,mode,mind=3.0):
    E,P=eng(sig,tgt,O,H,L,C,sl,tp,mode,0.40,96,mind); y=yr[E]
    a,b,c=P[y<=2022],P[y==2023],P[y>=2024]
    mo=pd.Series(P,index=T[E]).groupby(T[E].to_period('M')).sum()
    print(f"  {lab:52s} op/mes {len(P)/83:4.1f} {(P>0).mean()*100:3.0f}% | 20-22 PF {pf(a):.2f} | 2023 PF {pf(b):.2f} | 24-26 PF {pf(c):.2f} | total ${P.sum():+5.0f} | media/mes ${mo.mean():+4.0f}")
for tol in (0.0,0.10):
    w15=(M15.up.values-M15.lo.values)*tol; w30=(M30.up.values-M30.lo.values)*tol
    sell=(L<=M15.lo.values+w15)&(L<=M30.lo.values+w30)&(L>H1.lo.values)      # M15+M30 no suporte, H1 ainda nao tocou
    buy =(H>=M15.up.values-w15)&(H>=M30.up.values-w30)&(H<H1.up.values)
    sig=np.zeros(n,np.int8); sig[buy&~sell]=1; sig[sell&~buy]=-1
    tgt=np.where(sig==1,H1.up.values,H1.lo.values)
    print(f'\n== SEU JEITO: M15+M30 tocaram (tolerancia {int(tol*100)}%), H1 ainda nao -> entra buscando banda do H1')
    rep('SL 1300 / TP fixo 1100 (como no print)',sig,tgt,13.,11.,0)
    rep('SL 1300 / alvo = banda do H1',sig,tgt,13.,99.,1)
    rep('SL 1300 / alvo = banda H1 ou 1100, o mais perto',sig,tgt,13.,11.,2)
    for f,lab in ((h4T,'+ H4 a favor'),(h1T,'+ H1 do lado (fecha abaixo/acima da media)')):
        s2=np.where(sig==f,sig,0).astype(np.int8)
        rep('SL 1300 / alvo banda H1 '+lab,s2,tgt,13.,99.,1); rep('SL 1300 / TP 1100 '+lab,s2,tgt,13.,11.,0)
print('\n== distancia minima ate a banda do H1')
sell=(L<=M15.lo.values)&(L<=M30.lo.values)&(L>H1.lo.values); buy=(H>=M15.up.values)&(H>=M30.up.values)&(H<H1.up.values)
sig=np.zeros(n,np.int8); sig[buy&~sell]=1; sig[sell&~buy]=-1; tgt=np.where(sig==1,H1.up.values,H1.lo.values)
s4=np.where(sig==h4T,sig,0).astype(np.int8)
for md in (8.,11.,15.,20.):
    rep(f'alvo banda H1, distancia >= {int(md*100)} pts',sig,tgt,13.,99.,1,md)
    rep(f'alvo banda H1, distancia >= {int(md*100)} pts + H4',s4,tgt,13.,99.,1,md)
