exec(open('port.py').read().split("\nP={}")[0])
def bt1(sig,sl,tp1,dist,half,hold=192):
    out=[];i=0
    while i<n-2:
        d=sig[i]
        if d==0: i+=1; continue
        e=i+1;en=O[e];s_=en-d*sl;best=en;hit=False;r=0;rem=1.0;done=False
        for j in range(e,min(e+hold,n)):
            if (L[j]<=s_ if d==1 else H[j]>=s_): r+=rem*d*(s_-en);rem=0;done=True;break
            if not hit and (H[j]>=en+d*tp1 if d==1 else L[j]<=en+d*tp1):
                hit=True
                if half: r+=0.5*tp1; rem=0.5
                s_=max(s_,en) if d==1 else min(s_,en)        # no minimo trava a entrada
            best=max(best,H[j]) if d==1 else min(best,L[j])
            if hit:
                ns=best-d*dist
                if (ns-s_)*d>0: s_=ns
        if not done: r+=rem*d*(C[j]-en)
        out.append((e,r-COST)); i=j+1
    return np.array(out)
def show(lab,r):
    tt=T[r[:,0].astype(int)]; x=pd.Series(r[:,1],index=tt); eq=x.cumsum(); y=x.groupby(x.index.year).sum()
    pf=lambda v:v[v>0].sum()/-v[v<0].sum()
    tr,te=x[x.index<'2024'],x[x.index>='2024']
    print(f"  {lab:40s} op {len(x):4d} {(x>0).mean()*100:3.0f}% | total {x.sum():+6.0f} queda {(eq.cummax()-eq).max():4.0f} | treino PF {pf(tr):.2f} teste PF {pf(te):.2f} | anos+ {(y>0).sum()}/7")
    return x
base={'1_Rompimento_3TF':('ROMPIMENTO_3TF_M15_M30_H1',11),'2_Correcao_BB_H4':('A2_correcao_tendH4_e_H1',11),'3_Momentum_Londres_NY':('B2_momentum_Londres_fraco',15)}
for k,(s,sl) in base.items():
    print('\n==',k,f'SL {sl*100}')
    for half in (False,True):
        for tp1 in (11,16,22,33):
            for dist in (8,11,15,22):
                show(f"{'1/2 no TP1, ' if half else ''}TP1 {tp1*100} -> trail {dist*100}",bt1(S[s],sl,tp1,dist,half))
