import pandas as pd, numpy as np, itertools
exec(open('lab.py').read().split("S={}")[0])
def bt(sig,sl_a,tp_a,hold=96,act=None,trail=None):
    out=[];i=0
    while i<n-2:
        d=sig[i]
        if d==0 or np.isnan(ATR[i]): i+=1; continue
        e=i+1;en=O[e];a=ATR[i];sl=en-d*sl_a*a;tp=en+d*tp_a*a if tp_a else None;r=None;best=en
        for j in range(e,min(e+hold,n)):
            if (L[j]<=sl if d==1 else H[j]>=sl): r=d*(sl-en);break
            if tp is not None and (H[j]>=tp if d==1 else L[j]<=tp): r=tp_a*a;break
            best=max(best,H[j]) if d==1 else min(best,L[j])
            if act is not None and d*(best-en)>=act*a:
                ns=best-d*trail*a
                if (ns-sl)*d>0: sl=ns
        if r is None: r=d*(C[j]-en)
        out.append((e,r-COST)); i=j+1
    return np.array(out) if out else np.zeros((0,2))
S={}
day=T.normalize()
prevC=np.r_[C[0],C[:-1]]
# --- Suporte/Resistencia: maxima/minima do dia anterior (PDH/PDL)
dd=m.groupby(day).agg(dh=('high','max'),dl=('low','min'),dc=('close','last'))
PDH=dd.dh.shift(1).reindex(day).values; PDL=dd.dl.shift(1).reindex(day).values; PDC=dd.dc.shift(1).reindex(day).values
s=np.zeros(n,int); s[(C>PDH)&(prevC<=PDH)]=1; s[(C<PDL)&(prevC>=PDL)]=-1
S['SR_rompe_maxmin_dia_ant']=s; S['SR_rompe_maxmin_dia_ant_H1']=np.where(s==hT,s,0)
s=np.zeros(n,int); s[(H>=PDH)&(C<PDH)&(C<O)]=-1; s[(L<=PDL)&(C>PDL)&(C>O)]=1
S['SR_rejeita_maxmin_dia_ant']=s
# --- Pivots classicos diarios
P=(PDH+PDL+PDC)/3; R1=2*P-PDL; S1=2*P-PDH
s=np.zeros(n,int); s[(L<=S1)&(C>S1)&(C>O)]=1; s[(H>=R1)&(C<R1)&(C<O)]=-1
S['pivot_rejeita_S1R1']=s; S['pivot_rejeita_S1R1_H1']=np.where(s==hT,s,0)
s=np.zeros(n,int); s[(C>R1)&(prevC<=R1)]=1; s[(C<S1)&(prevC>=S1)]=-1
S['pivot_rompe_R1S1']=s; S['pivot_rompe_R1S1_H1']=np.where(s==hT,s,0)
# --- Swings (fractal k=5, confirmado k velas depois: sem olhar o futuro)
def swings(k):
    sh=pd.Series(H).rolling(2*k+1,center=True).max().values==H
    sl_=pd.Series(L).rolling(2*k+1,center=True).min().values==L
    return sh,sl_
for k in (3,5,10):
    sh,sl_=swings(k)
    lastH=np.full(n,np.nan); lastL=np.full(n,np.nan); pH=np.full(n,np.nan);pL=np.full(n,np.nan)
    tH=np.full(n,np.nan);tL=np.full(n,np.nan);ptH=np.full(n,np.nan);ptL=np.full(n,np.nan)
    ch=cl=np.nan; ph=pl=np.nan; ith=itl=pth=ptl=np.nan
    for i in range(n):
        j=i-k                                        # pivo em j so e conhecido em i
        if j>=0 and sh[j]: ph,pth=ch,ith; ch,ith=H[j],j
        if j>=0 and sl_[j]: pl,ptl=cl,itl; cl,itl=L[j],j
        lastH[i],lastL[i],pH[i],pL[i]=ch,cl,ph,pl; tH[i],tL[i],ptH[i],ptL[i]=ith,itl,pth,ptl
    idx=np.arange(n)
    # S/R por swing: rompe ultima maxima/minima confirmada
    s=np.zeros(n,int); s[(C>lastH)&(prevC<=lastH)]=1; s[(C<lastL)&(prevC>=lastL)]=-1
    S[f'swing{k}_rompe']=s; S[f'swing{k}_rompe_H1']=np.where(s==hT,s,0)
    # LTA: duas minimas ascendentes; LTB: duas maximas descendentes. Linha projetada ate agora.
    lta=pL+(lastL-pL)/(tL-ptL)*(idx-ptL); ltb=pH+(lastH-pH)/(tH-ptH)*(idx-ptH)
    upA=lastL>pL; dnB=lastH<pH
    s=np.zeros(n,int); s[dnB&(C>ltb)&(prevC<=np.r_[np.nan,ltb[:-1]])]=1; s[upA&(C<lta)&(prevC>=np.r_[np.nan,lta[:-1]])]=-1
    S[f'LTA_LTB_rompe_k{k}']=s; S[f'LTA_LTB_rompe_k{k}_H1']=np.where(s==hT,s,0)
    s=np.zeros(n,int); s[upA&(L<=lta)&(C>lta)&(C>O)]=1; s[dnB&(H>=ltb)&(C<ltb)&(C<O)]=-1
    S[f'LTA_LTB_toque_k{k}']=s; S[f'LTA_LTB_toque_k{k}_H1']=np.where(s==hT,s,0)
    # Fibonacci: perna = ultima minima -> ultima maxima (alta) ; zona 50-61.8% e fecha a favor
    rng=lastH-lastL; upleg=tH>tL
    f50u=lastH-0.5*rng; f618u=lastH-0.618*rng; f50d=lastL+0.5*rng; f618d=lastL+0.618*rng
    s=np.zeros(n,int)
    s[upleg&(hT==1)&(L<=f50u)&(L>=f618u-0.1*rng)&(C>f50u)&(C>O)]=1
    s[~upleg&(hT==-1)&(H>=f50d)&(H<=f618d+0.1*rng)&(C<f50d)&(C<O)]=-1
    S[f'fibo_50_618_k{k}']=s
rows=[]
grid=[(sl,tp,None,None) for sl,tp in itertools.product((1.0,1.5,2.0),(1.5,2.0,3.0))]+[(1.5,None,1.0,1.0),(1.5,None,1.5,1.0),(2.0,None,2.0,1.5)]
for name,sig in S.items():
    for sl_a,tp_a,act,trl in grid:
        r=bt(sig,sl_a,tp_a,act=act,trail=trl)
        a=stats(r,pd.Timestamp('2020'),pd.Timestamp('2024')); b=stats(r,pd.Timestamp('2024'),pd.Timestamp('2027'))
        yrs=[stats(r,pd.Timestamp(str(y)),pd.Timestamp(str(y+1)))[1] for y in range(2020,2027)]
        rows.append(dict(strat=name,sl=sl_a,tp=tp_a,trail=f'{act}/{trl}' if act else '-',n_tr=a[0],usd_tr=round(a[1]),pf_tr=round(a[2],2),n_te=b[0],usd_te=round(b[1]),pf_te=round(b[2],2),anos_pos=sum(y>0 for y in yrs),anos=[round(y) for y in yrs]))
df=pd.DataFrame(rows); df.to_pickle('lab2.pkl')
pd.set_option('display.width',260); pd.set_option('display.max_colwidth',60)
print(df.sort_values('pf_tr',ascending=False).groupby('strat').head(1).to_string(index=False))
