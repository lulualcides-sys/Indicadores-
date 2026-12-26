exec(open('/home/user/Indicadores-/03_projetos_proprios/Nexus_Gold_M15_Trio/robo/backtest_saidas_ng1.py').read().split("res=[]")[0])
res=[]; day=T.normalize().values; hr=T.hour.values
Cs=pd.Series(C); Hs=pd.Series(H); Ls=pd.Series(L)
def test(lab,s,minops=200):
    s=s.astype(np.int64).copy(); s[(s!=0)&(s!=h4T)]=0
    for SL,a1 in ((11.,22.),(11.,16.),(15.,22.)):
        E,P=eng(s,O,H,L,C,A,SL,0.,0,a1,SL,0.,0.,192,0.40)
        if len(P)>=minops: res.append(rep(f'{lab} SL{int(SL*100)}/a{int(a1*100)}',E,P))
ema=lambda x,k:pd.Series(x).ewm(span=k,adjust=False).mean().values
# RSI
d_=Cs.diff(); up=d_.clip(lower=0).ewm(alpha=1/14).mean(); dn=(-d_.clip(upper=0)).ewm(alpha=1/14).mean(); rsi=(100-100/(1+up/dn)).values
for lo in (30,40):
    s=np.zeros(n); s[(np.roll(rsi,1)<lo)&(rsi>=lo)]=1; s[(np.roll(rsi,1)>100-lo)&(rsi<=100-lo)]=-1; test(f'RSI volta de {lo}',s)
# MACD cruzando a favor
m=ema(C,12)-ema(C,26); sg=ema(m,9); x=m-sg
s=np.zeros(n); s[(np.roll(x,1)<0)&(x>0)&(m<0)]=1; s[(np.roll(x,1)>0)&(x<0)&(m>0)]=-1; test('MACD cruza abaixo de zero',s)
# Supertrend virada
for mult in (2.,3.):
    hl2=(H+L)/2; ub=hl2+mult*A; lb=hl2-mult*A; dirn=np.ones(n); fu=ub.copy(); fl=lb.copy()
    for i in range(1,n):
        fu[i]=ub[i] if (ub[i]<fu[i-1] or C[i-1]>fu[i-1]) else fu[i-1]
        fl[i]=lb[i] if (lb[i]>fl[i-1] or C[i-1]<fl[i-1]) else fl[i-1]
        dirn[i]=1 if C[i]>fu[i-1] else (-1 if C[i]<fl[i-1] else dirn[i-1])
    s=np.zeros(n); f=np.r_[0,np.diff(dirn)]; s[f>0]=1; s[f<0]=-1; test(f'Supertrend {mult} vira',s)
# Keltner toque contra a tendencia (pullback na banda de baixo em alta)
e20=ema(C,20)
for k in (1.5,2.0):
    s=np.zeros(n); s[(L<=e20-k*A)&(C>e20-k*A)]=1; s[(H>=e20+k*A)&(C<e20+k*A)]=-1; test(f'Keltner recuo {k}',s)
# Donchian M15 rompimento
for N in (48,96):
    hh=Hs.rolling(N).max().shift(1).values; ll=Ls.rolling(N).min().shift(1).values
    s=np.zeros(n); s[C>hh]=1; s[C<ll]=-1; s[np.roll(s,1)==s]=0; test(f'Donchian M15 {N}',s)
# Rompimento da faixa asiatica (0-8h servidor) entre 8h e 12h
ah=pd.Series(np.where(hr<8,H,np.nan)).groupby(day).transform('max').values
al=pd.Series(np.where(hr<8,L,np.nan)).groupby(day).transform('min').values
s=np.zeros(n); w=(hr>=8)&(hr<13); s[w&(C>ah)&(np.roll(C,1)<=ah)]=1; s[w&(C<al)&(np.roll(C,1)>=al)]=-1; test('Rompe faixa Asia',s,100)
# NY abertura: rompe faixa 15:30-16:30
nyh=pd.Series(np.where((hr==15)|((hr==16)&(T.minute.values<30)),H,np.nan)).groupby(day).transform('max').values
nyl=pd.Series(np.where((hr==15)|((hr==16)&(T.minute.values<30)),L,np.nan)).groupby(day).transform('min').values
s=np.zeros(n); w=(hr>=16)&(hr<20); s[w&(C>nyh)&(np.roll(C,1)<=nyh)]=1; s[w&(C<nyl)&(np.roll(C,1)>=nyl)]=-1; test('Rompe abertura NY',s,100)
# Engolfo na EMA21
e21=ema(C,21)
s=np.zeros(n); pb=np.roll(body,1)
s[(pb<0)&(body>0)&(C>np.roll(O,1))&(L<=e21)&(C>e21)]=1; s[(pb>0)&(body<0)&(C<np.roll(O,1))&(H>=e21)&(C<e21)]=-1; test('Engolfo na EMA21',s)
# Inside bar rompe
ib=(np.roll(H,1)<np.roll(H,2))&(np.roll(L,1)>np.roll(L,2))
s=np.zeros(n); s[ib&(C>np.roll(H,1))]=1; s[ib&(C<np.roll(L,1))]=-1; test('Inside bar rompe',s)
# 3 velas mesma cor + recuo
s=np.zeros(n); g3=(np.roll(body,2)>0)&(np.roll(body,3)>0)&(np.roll(body,4)>0)
r3=(np.roll(body,2)<0)&(np.roll(body,3)<0)&(np.roll(body,4)<0)
s[g3&(np.roll(body,1)<0)&(body>0)]=1; s[r3&(np.roll(body,1)>0)&(body<0)]=-1; test('Impulso-recuo-retoma',s)
# BB 2 TFs (M15+M30) variante "irmã" do NG1 e BB toque inferior a favor
mid=Cs.rolling(20).mean().values; sd=Cs.rolling(20).std().values
s=np.zeros(n); s[(L<=mid-2*sd)&(C>mid-2*sd)]=1; s[(H>=mid+2*sd)&(C<mid+2*sd)]=-1; test('BB recuo banda oposta',s)
s=np.zeros(n); s[(np.roll(C,1)<np.roll(mid,1))&(C>mid)&(body>0.3*A)]=1; s[(np.roll(C,1)>np.roll(mid,1))&(C<mid)&(-body>0.3*A)]=-1; test('Cruza media BB com corpo',s)
rng=np.random.default_rng(1); s=np.zeros(n); k=rng.choice(n,4000,replace=False); s[k]=rng.choice([-1,1],4000); test('CONTROLE aleatorio',s)
test('NG1 (referencia)',s1)
res.sort(key=lambda r:-r[0])
for m_,l in res[:30]: print(l)
print('...'); [print(l) for m_,l in res if 'CONTROLE' in l]
