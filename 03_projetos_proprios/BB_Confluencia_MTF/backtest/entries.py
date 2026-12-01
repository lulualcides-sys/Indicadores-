exec(open('port.py').read().split("\nP={}")[0])
d_=np.diff(C,prepend=C[0]); up_=pd.Series(np.maximum(d_,0)).ewm(alpha=1/14).mean(); dn_=pd.Series(np.maximum(-d_,0)).ewm(alpha=1/14).mean()
RSI=(100-100/(1+up_/dn_)).values
body=(C-O)/np.maximum(H-L,1e-9)
def run(sig,mode,sl,tp1,dist,hold=192,w=4):
    out=[];i=0
    while i<n-6:
        d=sig[i]
        if d==0: i+=1; continue
        e=None;en=None
        if mode=='base': e=i+1;en=O[e]
        elif mode=='confirma': 
            if d*(C[i+1]-C[i])>0: e=i+2;en=O[e]
        elif mode=='rompe_candle':
            lvl=H[i] if d==1 else L[i]
            for j in range(i+1,i+1+w):
                if (H[j]>lvl if d==1 else L[j]<lvl): e=j;en=max(lvl,O[j]) if d==1 else min(lvl,O[j]);break
        elif mode.startswith('limite'):
            off=int(mode[6:])/100; lvl=O[i+1]-d*off
            for j in range(i+1,i+1+w):
                if (L[j]<=lvl if d==1 else H[j]>=lvl): e=j;en=min(lvl,O[j]) if d==1 else max(lvl,O[j]);break
        elif mode=='candle_forte':
            if d*body[i]>0.5: e=i+1;en=O[e]
        elif mode=='rsi':
            if (RSI[i]>50 if d==1 else RSI[i]<50): e=i+1;en=O[e]
        elif mode=='tend_H4':
            if h4T[i]==d: e=i+1;en=O[e]
        if e is None: i+=1; continue
        s_=en-d*sl;best=en;hit=False;r=None
        # na vela de entrada usa so o que vem depois do preco de entrada: conservador -> checa stop
        for j in range(e,min(e+hold,n)):
            if (L[j]<=s_ if d==1 else H[j]>=s_): r=d*(s_-en);break
            if not hit and (H[j]>=en+d*tp1 if d==1 else L[j]<=en+d*tp1): hit=True; s_=max(s_,en) if d==1 else min(s_,en)
            best=max(best,H[j]) if d==1 else min(best,L[j])
            if hit:
                ns=best-d*dist
                if (ns-s_)*d>0: s_=ns
        if r is None: r=d*(C[j]-en)
        out.append((e,r-COST)); i=j+1
    return np.array(out) if out else np.zeros((0,2))
base={'1_Rompimento_3TF':('ROMPIMENTO_3TF_M15_M30_H1',11,16,11),'2_Correcao_BB_H4':('A2_correcao_tendH4_e_H1',11,30,15),'3_Momentum_Londres_NY':('B2_momentum_Londres_fraco',15,22,11)}
modes=['base','confirma','rompe_candle','limite300','limite500','candle_forte','rsi','tend_H4']
pf=lambda v:v[v>0].sum()/max(1e-9,-v[v<0].sum())
for k,(s,sl,tp1,dist) in base.items():
    print('\n==',k)
    for md in modes:
        r=run(S[s],md,sl,tp1,dist)
        if len(r)==0: print('  ',md,'sem trades'); continue
        x=pd.Series(r[:,1],index=T[r[:,0].astype(int)]); eq=x.cumsum(); y=x.groupby(x.index.year).sum()
        tr,te=x[x.index<'2024'],x[x.index>='2024']
        print(f"  {md:14s} op {len(x):4d} {(x>0).mean()*100:3.0f}% | total {x.sum():+6.0f} queda {(eq.cummax()-eq).max():4.0f} | treino {tr.sum():+5.0f} PF {pf(tr):.2f} | teste {te.sum():+5.0f} PF {pf(te):.2f} | anos+ {(y>0).sum()}/7")
