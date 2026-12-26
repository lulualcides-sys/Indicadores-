exec(open('/home/user/Indicadores-/03_projetos_proprios/Nexus_Gold_M15_Trio/robo/backtest_saidas_ng1.py').read().split("res=[]")[0])
import itertools
day=T.normalize(); res=[]
def test(lab,s,minops=150):
    for SL,a1,mv in ((11.,16.,11.),(11.,22.,11.),(15.,22.,15.)):
        E,P=eng(s.astype(np.int64),O,H,L,C,A,SL,0.,0,a1,mv,0.,0.,192,0.40)
        if len(P)>=minops: res.append(rep(f'{lab} SL{int(SL*100)}/a{int(a1*100)}',E,P))
# ---- 1) VWAP do dia (preco tipico, sem volume real -> peso igual) + tendencia
tp=(H+L+C)/3
cum=pd.Series(tp).groupby(day.values).cumsum().values; cnt=pd.Series(np.ones(n)).groupby(day.values).cumsum().values
vw=cum/cnt
dev=pd.Series(tp-vw).groupby(day.values).transform(lambda x:x.expanding().std()).values
e55=pd.Series(C).ewm(span=55,adjust=False).mean().values
for k in (0.0,1.0):
  for fh in (0,1):
    s=np.zeros(n,int)
    b=(L<=vw-k*dev)&(C>vw-k*dev)&(C>e55)&(np.roll(C,1)>np.roll(vw,1)); s[b]=1
    v=(H>=vw+k*dev)&(C<vw+k*dev)&(C<e55)&(np.roll(C,1)<np.roll(vw,1)); s[v]=-1
    if fh: s[(s!=0)&(s!=h4T)]=0
    s[(cnt<8)]=0   # so depois de 2h de pregao
    test(f'VWAP recuo k{k} H4{fh}',s)
# ---- 2) Varredura de liquidez: rompe max/min do dia anterior e FECHA de volta dentro, a favor do H4
dh=pd.Series(H).groupby(day.values).max(); dl=pd.Series(L).groupby(day.values).min()
pdh=dh.shift(1).reindex(day.values).values; pdl=dl.shift(1).reindex(day.values).values
for fh in (0,1):
  for corpo in (0.0,0.4):
    s=np.zeros(n,int)
    s[(L<pdl)&(C>pdl)&(body>corpo)]=1      # caca stops embaixo e volta: compra
    s[(H>pdh)&(C<pdh)&(-body>corpo)]=-1
    if fh: s[(s!=0)&(s!=h4T)]=0
    test(f'Varredura dia ant. H4{fh} corpo{corpo}',s,100)
# ---- 3) Squeeze: BB(20,2) dentro do Keltner(20,1.5ATR) por 6+ velas, rompe a favor do H4
mid=pd.Series(C).rolling(20).mean().values; sd=pd.Series(C).rolling(20).std().values
sq=(mid+2*sd<mid+1.5*A)&(mid-2*sd>mid-1.5*A)
sqn=pd.Series(sq.astype(int)).rolling(6).sum().values
was=np.roll(sqn,1)>=6
for fh in (0,1):
    s=np.zeros(n,int); s[was&(C>mid+2*sd)]=1; s[was&(C<mid-2*sd)]=-1
    if fh: s[(s!=0)&(s!=h4T)]=0
    test(f'Squeeze rompe H4{fh}',s,100)
rng=np.random.default_rng(1); s=np.zeros(n,int); k=rng.choice(n,3000,replace=False); s[k]=rng.choice([-1,1],3000); test('CONTROLE aleatorio',s)
s=s1.copy(); test('NG1 (referencia)',s)
res.sort(key=lambda r:-r[0])
for m,l in res: print(l)
