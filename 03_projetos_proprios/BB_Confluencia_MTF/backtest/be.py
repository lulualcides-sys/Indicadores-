exec(open('combo.py').read().split("\ntests=")[0])
def runbe(sig,sl,tp1,dist,be,hold=192):
    out=[];i=0
    while i<n-6:
        d=sig[i]
        if d==0: i+=1; continue
        e=i+1;en=O[e];s_=en-d*sl;best=en;hit=False;r=None
        for j in range(e,min(e+hold,n)):
            if (L[j]<=s_ if d==1 else H[j]>=s_): r=d*(s_-en);break
            if not hit and (H[j]>=en+d*tp1 if d==1 else L[j]<=en+d*tp1): hit=True; s_=max(s_,en) if d==1 else min(s_,en)
            best=max(best,H[j]) if d==1 else min(best,L[j])
            if be and d*(best-en)>=be: s_=max(s_,en) if d==1 else min(s_,en)
            if hit:
                ns=best-d*dist
                if (ns-s_)*d>0: s_=ns
        if r is None: r=d*(C[j]-en)
        out.append((e,r-COST)); i=j+1
    return np.array(out)
w=M15.up.values-M15.lo.values if 'M15' in dir() else None
s2=filt(S['A2_correcao_tendH4_e_H1'],['forte'])
s1=filt(S['ROMPIMENTO_3TF_M15_M30_H1'],['tendH4'])
for nm,sig,sl,tp,tr in (('NG2',s2,11,30,15),('NG1',s1,11,16,11)):
    for be in (0,8,11,16,22):
        r=runbe(sig,sl,tp,tr,be); x=pd.Series(r[:,1],index=T[r[:,0].astype(int)]); eq=x.cumsum(); y=x.groupby(x.index.year).sum()
        print(f"{nm} proteger {be*100:5.0f}: op {len(x)} {(x>0).mean()*100:3.0f}% total ${x.sum():+6.0f} PF {pf(x.values):.2f} queda ${(eq.cummax()-eq).max():.0f} anos+ {(y>0).sum()}/7")
