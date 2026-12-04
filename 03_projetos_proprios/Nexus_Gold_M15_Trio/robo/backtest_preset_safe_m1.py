exec(open('/home/user/Indicadores-/03_projetos_proprios/Nexus_Gold_M15_Trio/robo/backtest_saidas_ng1.py').read().split("res=[]")[0])
import numba
m1=pd.read_csv('data/big.csv',parse_dates=['datetime']).set_index('datetime')
mt=m1.index.values; mO=m1.open.values;mH=m1.high.values;mL=m1.low.values;mC=m1.close.values
idx=np.where(s1!=0)[0]; et=T[np.minimum(idx+1,len(T)-1)].values
ei=np.searchsorted(mt,et); d=s1[idx]
@numba.njit
def run(ei,d,O,H,L,C,sl,tp,ts,lk,cost,hold):
    out=np.zeros(len(ei)); used=np.zeros(len(ei),np.bool_); busy=-1
    for k in range(len(ei)):
        e=ei[k]
        if e<=busy or e>=len(C)-1: continue
        dd=d[k]; en=O[e]; s=en-dd*sl; t=en+dd*tp; best=en; r=0.0; j=e; done=False
        while j<min(e+hold,len(C)):
            if (dd==1 and L[j]<=s) or (dd==-1 and H[j]>=s): r=dd*(s-en); done=True; break
            if (dd==1 and H[j]>=t) or (dd==-1 and L[j]<=t): r=dd*(t-en); done=True; break
            best=max(best,H[j]) if dd==1 else min(best,L[j])
            if dd*(best-en)>=ts:
                ns=best-dd*lk
                if (dd==1 and ns>s) or (dd==-1 and ns<s): s=ns
            j+=1
        if not done: j=min(j,len(C)-1); r=dd*(C[j]-en)
        out[k]=r-cost; used[k]=True; busy=j
    return out,used
for lab,p in (('preset Safe (SL500 TP1000 trail 100/50)',(5.,10.,1.,0.5)),('SL1100 TP2200 trail 300/150',(11.,22.,3.,1.5)),('NG1-like SL1100 trail 1600/1100',(11.,99.,16.,11.))):
    P,u=run(ei,d,mO,mH,mL,mC,*p,0.40,2880); E=np.minimum(idx+1,len(T)-1)[u]; print(rep(lab,E,P[u])[1])
