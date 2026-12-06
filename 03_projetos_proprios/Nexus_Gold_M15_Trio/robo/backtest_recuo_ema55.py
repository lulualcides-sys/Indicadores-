exec(open('/home/user/Indicadores-/03_projetos_proprios/Nexus_Gold_M15_Trio/robo/backtest_saidas_ng1.py').read().split("res=[]")[0])
e=pd.Series(C).ewm(span=55,adjust=False).mean().values
res=[]
for lb in (4,8,16):
  sl_up=e>np.roll(e,lb); sl_dn=e<np.roll(e,lb)
  for tol in (0.0,0.2):
    tb=(L<=e+tol*A)&(C>e); ts=(H>=e-tol*A)&(C<e)
    for away in (0,1):
      if away:
        fa=pd.Series(H-e).rolling(20).max().values>1.5*A; fb=pd.Series(e-L).rolling(20).max().values>1.5*A
      else: fa=fb=np.ones(n,bool)
      # primeiro toque: vela anterior inteira do lado da tendencia
      pa=np.roll(L,1)>np.roll(e,1); pbb=np.roll(H,1)<np.roll(e,1)
      for h4 in (0,1):
        sig=np.zeros(n,np.int64); sig[sl_up&tb&fa&pa]=1; sig[sl_dn&ts&fb&pbb]=-1
        if h4: sig[(sig!=0)&(sig!=h4T)]=0
        E,P=eng(sig,O,H,L,C,A,11.,0.,0,16.,11.,0.,0.,192,0.40)
        if len(P)>80: res.append(rep(f"inclin {lb:2d} tol {tol} afastado {away} H4 {h4}",E,P))
# controle aleatorio
rng=np.random.default_rng(1); sig=np.zeros(n,np.int64); k=rng.choice(n,4000,replace=False); sig[k]=rng.choice([-1,1],4000)
E,P=eng(sig,O,H,L,C,A,11.,0.,0,16.,11.,0.,0.,192,0.40); res.append(rep("CONTROLE aleatorio",E,P))
E,P=eng(s1,O,H,L,C,A,11.,0.,0,16.,11.,0.,0.,192,0.40); res.append(rep("NG1 (referencia)",E,P))
res.sort(key=lambda r:-r[0])
for m,l in res: print(l)
