exec(open('mport3.py').read().split("\nseries={}; info={}")[0])
keys=[
 ('ichimoku_TK_nuvem','segue','sessao+vol_baixa',15,22,8),('BOS_k10','segue','vol_alta+rsi',15,60,15),('CHoCH_k10','segue','h4+h1',20,7,8),
 ('ema20x50','inverso','sessao+vetor',5,11,15),('fibo618_dia_ant','inverso','vol_alta',30,60,8),('pin_bar','inverso','vol_baixa+ny',30,7,15),
 ('reteste_k3','segue','vol_baixa+ny',30,11,11),('CHoCH_k3','segue','h1+ny',30,16,0),('sweep_liquidez_asia','inverso','h1+corpo',30,7,0)]
class Rw: pass
@numba.njit
def eng2(sig,O,H,L,C,sl,tp1,trail,cost,hold,busy):
    # busy: barras ocupadas pela carteira (para modo 'uma por vez'); retorna entrada, saida, dir, pnl
    n=len(sig); E=np.empty(n,np.int64); X=np.empty(n,np.int64); Dd=np.empty(n,np.int64); P=np.empty(n); k=0; i=0
    while i<n-2:
        dd=sig[i]
        if dd==0 or busy[i+1]: i+=1; continue
        e=i+1; en=O[e]; s=en-dd*sl; best=en; hit=False; rr=0.0; done=False; j=e
        while j<min(e+hold,n):
            if (dd==1 and L[j]<=s) or (dd==-1 and H[j]>=s): rr=dd*(s-en); done=True; break
            if not hit and ((dd==1 and H[j]>=en+dd*tp1) or (dd==-1 and L[j]<=en+dd*tp1)):
                if trail==0.0: rr=tp1; done=True; break
                hit=True
                if (en-s)*dd>0: s=en
            if dd==1: best=max(best,H[j])
            else: best=min(best,L[j])
            if hit:
                ns=best-dd*trail
                if (ns-s)*dd>0: s=ns
            j+=1
        if not done:
            j=min(j,n-1); rr=dd*(C[j]-en)
        E[k]=e; X[k]=j; Dd[k]=dd; P[k]=rr-cost; k+=1; i=j+1
    return E[:k],X[:k],Dd[:k],P[:k]
sigs=[]
for g_,dr,f,sl,tp,trl in keys:
    rw=Rw(); rw.gatilho=g_; rw.direcao=dr; rw.filtro=f; sigs.append((mk(rw),sl,tp,trl))
# 1) independente: medir sobreposicao
pos=np.zeros((len(keys),n),np.int8); tot=[]
for q,(s,sl,tp,trl) in enumerate(sigs):
    E,X,Dd,P=eng2(s,O,H,L,C,sl,tp,trl,0.40,192,np.zeros(n,np.bool_))
    for e,x,d in zip(E,X,Dd): pos[q,e:x+1]=d
    tot.append(pd.Series(P,index=T[E]))
lon=(pos==1).sum(0); sho=(pos==-1).sum(0); anyp=(pos!=0).sum(0)>0
print(f"Independente: tempo com posicao {anyp.mean()*100:.0f}% | compra e venda abertas juntas {((lon>0)&(sho>0)).sum()/anyp.sum()*100:.1f}% do tempo posicionado | max posicoes simultaneas {(pos!=0).sum(0).max()} | media quando posicionado {(pos!=0).sum(0)[anyp].mean():.2f}")
def rep(lab,x):
    x=x.sort_index(); v=x.groupby(x.index.normalize()).sum()
    for nm,a,b in (('20-23','2000','2024'),('INTOCADO 24-26','2024','2100')):
        w=v[(v.index>=a)&(v.index<b)]; mo=w.groupby(w.index.to_period('M')).sum(); eq=w.cumsum()
        print(f"  {lab:34s} {nm:15s} op/mes {len(x[(x.index>=a)&(x.index<b)])/(48 if nm=='20-23' else 35):5.1f} | media/mes ${mo.mean():4.0f} | meses+ {(mo>0).mean()*100:3.0f}% | pior mes ${mo.min():5.0f} | queda ${(eq.cummax()-eq).max():4.0f}")
rep('9 independentes (como antes)',pd.concat(tot))
# 2) uma operacao por vez: prioridade pela ordem / primeiro sinal que aparecer
@numba.njit
def merge(S,O,H,L,C,SL,TP,TR,cost,hold):
    m_,n=S.shape; E=np.empty(n,np.int64); P=np.empty(n); k=0; i=0
    while i<n-2:
        dd=0; q=-1
        for z in range(m_):
            if S[z,i]!=0: dd=S[z,i]; q=z; break
        if dd==0: i+=1; continue
        sl=SL[q];tp1=TP[q];trail=TR[q]
        e=i+1; en=O[e]; s=en-dd*sl; best=en; hit=False; rr=0.0; done=False; j=e
        while j<min(e+hold,n):
            if (dd==1 and L[j]<=s) or (dd==-1 and H[j]>=s): rr=dd*(s-en); done=True; break
            if not hit and ((dd==1 and H[j]>=en+dd*tp1) or (dd==-1 and L[j]<=en+dd*tp1)):
                if trail==0.0: rr=tp1; done=True; break
                hit=True
                if (en-s)*dd>0: s=en
            if dd==1: best=max(best,H[j])
            else: best=min(best,L[j])
            if hit:
                ns=best-dd*trail
                if (ns-s)*dd>0: s=ns
            j+=1
        if not done:
            j=min(j,n-1); rr=dd*(C[j]-en)
        E[k]=e; P[k]=rr-cost; k+=1; i=j+1
    return E[:k],P[:k]
Sm=np.array([s for s,_,_,_ in sigs]); SLa=np.array([a for _,a,_,_ in sigs],float); TPa=np.array([b for _,_,b,_ in sigs],float); TRa=np.array([c for _,_,_,c in sigs],float)
E,P=merge(Sm,O,H,L,C,SLa,TPa,TRa,0.40,192); rep('UMA por vez (1o sinal ganha)',pd.Series(P,index=T[E]))
# 3) sem posicoes opostas: cada estrategia opera, mas ignora sinal contrario a posicao aberta de outra
busy_dir=np.zeros(n,np.int8); allp=[]
order=sorted(range(len(sigs)),key=lambda q:-1)
cur=np.zeros(n,np.int8); res=[]
for q,(s,sl,tp,trl) in enumerate(sigs):
    s2=s.copy(); s2[(cur!=0)&(np.sign(cur)!=s2)&(s2!=0)]=0
    E,X,Dd,P=eng2(s2,O,H,L,C,sl,tp,trl,0.40,192,np.zeros(n,np.bool_))
    for e,x,d in zip(E,X,Dd): cur[e:x+1]+=d
    res.append(pd.Series(P,index=T[E]))
rep('Varias, mas nunca compra+venda juntas',pd.concat(res))
