exec(open('backtest_mega_familias.py').read().split("ema=lambda")[0])
def test2(lab,s,minops=150):
    for fh in (0,1):
        s2=s.astype(np.int64).copy()
        if fh: s2[(s2!=0)&(s2!=h4T)]=0
        for SL,a1 in ((11.,22.),(15.,22.)):
            E,P=eng(s2,O,H,L,C,A,SL,0.,0,a1,SL,0.,0.,192,0.40)
            if len(P)>=minops: res.append(rep(f'{lab} {"+H4" if fh else "seco"} SL{int(SL*100)}',E,P))
Hs=pd.Series(H); Ls=pd.Series(L)
# FIBONACCI: perna das ultimas N velas; alta se a maxima veio depois da minima
for N in (48,96,192):
    hh=Hs.rolling(N).max().shift(1).values; ll=Ls.rolling(N).min().shift(1).values
    ih=Hs.rolling(N).apply(np.argmax,raw=True).shift(1).values; il=Ls.rolling(N).apply(np.argmin,raw=True).shift(1).values
    up=ih>il; leg=hh-ll; ok=leg>4*A
    for f in (0.382,0.5,0.618):
        lvb=hh-f*leg; lvs=ll+f*leg
        s=np.zeros(n); s[ok&up&(L<=lvb)&(C>lvb)&(L>ll)]=1; s[ok&~up&(H>=lvs)&(C<lvs)&(H<hh)]=-1
        test2(f'Fibo {f} perna {N}',s)
# SUP/RES 1: pivo diario classico (S1/R1 rejeicao)
day=T.normalize()
dh=Hs.groupby(day.values).max(); dl=Ls.groupby(day.values).min(); dc=pd.Series(C).groupby(day.values).last()
pp=((dh+dl+dc)/3).shift(1); r1=(2*pp-dl.shift(1)); s1_=(2*pp-dh.shift(1))
PP,R1,S1=[x.reindex(day.values).values for x in (pp,r1,s1_)]
s=np.zeros(n); s[(L<=S1)&(C>S1)]=1; s[(H>=R1)&(C<R1)]=-1; test2('Pivo S1/R1 rejeicao',s)
s=np.zeros(n); s[(L<=PP)&(C>PP)&(np.roll(C,1)>PP)]=1; s[(H>=PP)&(C<PP)&(np.roll(C,1)<PP)]=-1; test2('Pivo central reteste',s)
s=np.zeros(n); s[(np.roll(C,1)<R1)&(C>R1)]=1; s[(np.roll(C,1)>S1)&(C<S1)]=-1; test2('Pivo rompe R1/S1',s)
# SUP/RES 2: fractais (topo/fundo de 5 velas de cada lado) -> nivel; rejeicao e rompimento
k=5
fh_=(Hs==Hs.rolling(2*k+1,center=True).max()); fl_=(Ls==Ls.rolling(2*k+1,center=True).min())
res_lv=Hs.where(fh_).shift(k).ffill().values; sup_lv=Ls.where(fl_).shift(k).ffill().values  # so conhecido k velas depois
s=np.zeros(n); s[(L<=sup_lv)&(C>sup_lv)]=1; s[(H>=res_lv)&(C<res_lv)]=-1; test2('Fractal sup/res rejeicao',s)
s=np.zeros(n); s[(np.roll(C,1)<=res_lv)&(C>res_lv)]=1; s[(np.roll(C,1)>=sup_lv)&(C<sup_lv)]=-1; test2('Fractal sup/res rompe',s)
# numeros redondos (25 dolares)
lv=np.round(C/25)*25
s=np.zeros(n); s[(L<=lv)&(C>lv)&(np.roll(L,1)>lv)]=1; s[(H>=lv)&(C<lv)&(np.roll(H,1)<lv)]=-1; test2('Numero redondo $25 rejeicao',s)
rng=np.random.default_rng(1); s=np.zeros(n); kk=rng.choice(n,4000,replace=False); s[kk]=rng.choice([-1,1],4000); test2('CONTROLE aleatorio',s)
res.sort(key=lambda r:-r[0])
for m_,l in res: print(l)
