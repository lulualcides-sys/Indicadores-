exec(open('mass.py').read().split("\nTR={}")[0])
sma=pd.Series(C).rolling(12).mean().values
# sinal no fechamento da barra i: abriu abaixo e fechou acima da media (aprox. do original)
buyX=(O<sma)&(C>sma); sellX=(O>sma)&(C<sma)
adx_src=open('mass3.py').read()
upm=np.r_[0,H[1:]-H[:-1]]; dnm=np.r_[0,L[:-1]-L[1:]]
pdm=np.where((upm>dnm)&(upm>0),upm,0); ndm=np.where((dnm>upm)&(dnm>0),dnm,0)
atrw=pd.Series(tr).ewm(alpha=1/14).mean().values
pdi=100*pd.Series(pdm).ewm(alpha=1/14).mean().values/atrw; ndi=100*pd.Series(ndm).ewm(alpha=1/14).mean().values/atrw
adx=pd.Series(100*np.abs(pdi-ndi)/np.maximum(pdi+ndi,1e-9)).ewm(alpha=1/14).mean().values
yr=T.year.values
@numba.njit
def rev(buy,sell,O,H,L,C,cost,mode,sl,tp,trail,minhold):
    # mode 0: sai no cruzamento contrario; mode 1: SL/TP (+trail); mode 2: cruzamento contrario OU SL
    n=len(O); E=np.empty(n,np.int64); P=np.empty(n); k=0; i=0
    while i<n-2:
        d=1 if buy[i] else (-1 if sell[i] else 0)
        if d==0: i+=1; continue
        e=i+1; en=O[e]; s=en-d*sl; best=en; hit=False; r=0.0; done=False; j=e
        while j<n-1:
            if mode>=1 and ((d==1 and L[j]<=s) or (d==-1 and H[j]>=s)): r=d*(s-en); done=True; break
            if mode==1 and not hit and ((d==1 and H[j]>=en+d*tp) or (d==-1 and L[j]<=en+d*tp)):
                if trail==0.0: r=tp; done=True; break
                hit=True
                if (en-s)*d>0: s=en
            if d==1: best=max(best,H[j])
            else: best=min(best,L[j])
            if hit:
                ns=best-d*trail
                if (ns-s)*d>0: s=ns
            if mode!=1 and j-e>=minhold and ((d==1 and sell[j]) or (d==-1 and buy[j])): r=d*(O[j+1]-en); j=j+1; done=True; break
            if j-e>=500: r=d*(C[j]-en); done=True; break
            j+=1
        if not done: r=d*(C[j]-en)
        E[k]=e; P[k]=r-cost; k+=1; i=j
    return E[:k],P[:k]
pf=lambda v:v[v>0].sum()/max(1e-9,-v[v<0].sum())
def rep(lab,b,s_,mode=0,sl=99.,tp=99.,trail=0.,mh=0):
    E,P=rev(b,s_,O,H,L,C,0.40,mode,sl,tp,trail,mh); y=yr[E]
    print(f"  {lab:52s} op/mes {len(P)/83:5.1f} acerto {(P>0).mean()*100:3.0f}% media/op ${P.mean():+5.2f} | PF 20-22 {pf(P[y<=2022]):.2f} 2023 {pf(P[y==2023]):.2f} 24-26 {pf(P[y>=2024]):.2f} | total ${P.sum():+6.0f}")
f=lambda m:(buyX&m(1),sellX&m(-1))
print('== ORIGINAL e filtros de entrada (saida: cruzamento contrario)')
rep('ORIGINAL (cruza e sai no cruzamento)',buyX,sellX)
rep('+ tendencia H4',*f(lambda d:h4T==d))
rep('+ H1 do lado da media',*f(lambda d:h1T==d))
rep('+ ADX>25',*f(lambda d:adx>25))
rep('+ H4 + ADX>25',*f(lambda d:(h4T==d)&(adx>25)))
rep('+ candle forte (corpo>0.5)',*f(lambda d:d*body>0.5))
rep('+ H4 + candle forte',*f(lambda d:(h4T==d)&(d*body>0.5)))
rep('+ sessao 07-17 UTC',*f(lambda d:(hour>=7)&(hour<17)))
print('== saida melhor (com H4 + candle forte)')
b2,s2=f(lambda d:(h4T==d)&(d*body>0.5))
for sl,tp,trl in ((11,22,0),(11,16,11),(15,22,11),(15,33,15),(8,16,8)):
    rep(f'H4+forte, SL {sl*100} TP1 {tp*100} movel {trl*100}',b2,s2,1,sl,tp,trl)
rep('H4+forte, sai no cruzamento OU SL 1500',b2,s2,2,15.,99.,0.)
rep('H4+forte, sai no cruzamento so apos 4 velas',b2,s2,0,99,99,0,4)
@numba.njit
def rev2(buy,sell,xb,xs,O,H,L,C,cost,sl,minhold):
    n=len(O); E=np.empty(n,np.int64); P=np.empty(n); k=0; i=0
    while i<n-2:
        d=1 if buy[i] else (-1 if sell[i] else 0)
        if d==0: i+=1; continue
        e=i+1; en=O[e]; s=en-d*sl; r=0.0; j=e
        while j<n-2:
            if (d==1 and L[j]<=s) or (d==-1 and H[j]>=s): r=d*(s-en); break
            if j-e>=minhold and ((d==1 and xs[j]) or (d==-1 and xb[j])): r=d*(O[j+1]-en); j+=1; break
            j+=1
        E[k]=e; P[k]=r-cost; k+=1; i=j
    return E[:k],P[:k]
def rep2(lab,b,s_,sl=999.,mh=0):
    E,P=rev2(b,s_,buyX,sellX,O,H,L,C,0.40,sl,mh); y=yr[E]
    print(f"  {lab:52s} op/mes {len(P)/83:5.1f} acerto {(P>0).mean()*100:3.0f}% media/op ${P.mean():+5.2f} | PF 20-22 {pf(P[y<=2022]):.2f} 2023 {pf(P[y==2023]):.2f} 24-26 {pf(P[y>=2024]):.2f} | total ${P.sum():+6.0f}")
print('== entrada filtrada, saida no cruzamento NORMAL')
for lab,m in (('H4',lambda d:h4T==d),('H1 lado',lambda d:h1T==d),('H4+H1',lambda d:(h4T==d)&(h1T==d)),('H4+forte',lambda d:(h4T==d)&(d*body>0.5)),('H4+H1+forte',lambda d:(h4T==d)&(h1T==d)&(d*body>0.5))):
    b,s_=f(m)
    rep2(lab+' | sai no cruzamento',b,s_)
    rep2(lab+' | sai no cruzamento apos 4 velas',b,s_,999.,4)
    rep2(lab+' | cruzamento apos 4 velas + SL 1500',b,s_,15.,4)
