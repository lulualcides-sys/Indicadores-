import pandas as pd, numpy as np, itertools
src3=open('lab3.py').read().split("\nrows=[]")[0]
exec(src3); S3=dict(S)
src2=open('lab2.py').read(); exec(src2.split("\nS={}")[0]+"\nS={}\nday=T.normalize()\nprevC=np.r_[C[0],C[:-1]]\n"+src2.split("\nprevC=np.r_[C[0],C[:-1]]")[1].split("\nrows=[]")[0])
S.update(S3)
# 3TF original (M15+M30+H1) rompimento
M30=alignTF(bbdf(rs('30min')),'30min')
tl=lambda df:(df.up.values-df.lo.values)*0.10
nU=(H>=M15.up.values-tl(M15))&(H>=M30.up.values-tl(M30))&(H>=H1.up.values-tl(H1))
nL=(L<=M15.lo.values+tl(M15))&(L<=M30.lo.values+tl(M30))&(L<=H1.lo.values+tl(H1))
h1s=H1.mid.values-pd.Series(H1.mid.values).shift(16).values
s=np.zeros(n,int); s[nU&~nL&(C<M15.up.values)&(h1s>0)]=1; s[nL&~nU&(C>M15.lo.values)&(h1s<0)]=-1
S['ROMPIMENTO_3TF_M15_M30_H1']=s
def btp(sig,sl,tp,hold=96,act=None,trl=None):
    out=[];i=0
    while i<n-2:
        d=sig[i]
        if d==0: i+=1; continue
        e=i+1;en=O[e];s_=en-d*sl;t=en+d*tp if tp else None;r=None;best=en
        for j in range(e,min(e+hold,n)):
            if (L[j]<=s_ if d==1 else H[j]>=s_): r=d*(s_-en);break
            if t is not None and (H[j]>=t if d==1 else L[j]<=t): r=tp;break
            best=max(best,H[j]) if d==1 else min(best,L[j])
            if act and d*(best-en)>=act:
                ns=best-d*trl
                if (ns-s_)*d>0: s_=ns
        if r is None: r=d*(C[j]-en)
        out.append((e,r-COST)); i=j+1
    return np.array(out) if out else np.zeros((0,2))
grid=[(sl,tp,None,None) for sl,tp in itertools.product((5,8,11,15,20,30),(7,11,16,22,33,45,60))]
grid+=[(sl,None,a,t) for sl in (11,15,20) for a,t in ((11,8),(15,11),(22,11),(30,15))]
rows=[]
for name,sig in S.items():
    for sl,tp,a,t in grid:
        r=btp(sig,sl,tp,act=a,trl=t)
        A=stats(r,pd.Timestamp('2020'),pd.Timestamp('2024')); B=stats(r,pd.Timestamp('2024'),pd.Timestamp('2027'))
        yrs=[stats(r,pd.Timestamp(str(y)),pd.Timestamp(str(y+1)))[1] for y in range(2020,2027)]
        x=r[:,1] if len(r) else np.zeros(1); eq=np.cumsum(x); dd=(np.maximum.accumulate(eq)-eq).max()
        rows.append(dict(strat=name,sl=sl*100,tp=(tp or 0)*100,trail=f'{a*100}/{t*100}' if a else '-',n=len(r),usd_tr=round(A[1]),pf_tr=round(A[2],2),usd_te=round(B[1]),pf_te=round(B[2],2),total=round(x.sum()),dd=round(dd),anos_pos=sum(y>0 for y in yrs),anos=[round(y) for y in yrs]))
df=pd.DataFrame(rows); df.to_pickle('lab4.pkl')
ok=df[(df.usd_tr>0)&(df.usd_te>0)]
print('estrategias',len(S),'combinacoes',len(df),'positivas treino+teste',len(ok))
pd.set_option('display.width',260)
print(ok.groupby('strat').size().sort_values(ascending=False).to_string())
print(ok[ok.anos_pos>=6].sort_values('pf_tr',ascending=False).head(30).to_string(index=False))
