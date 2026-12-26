exec(open("trio.py").read().split("D=pd.DataFrame(S)")[0])
S_trio=dict(S)
exec(open('/home/user/Indicadores-/03_projetos_proprios/Nexus_Gold_M15_Trio/robo/backtest_saidas_ng1.py').read().split("res=[]")[0])
Hs=pd.Series(H); Ls=pd.Series(L)
def add(nome,s,SL):
    s=s.astype(np.int64); s[(s!=0)&(s!=h4T)]=0
    E,P=eng(s,O,H,L,C,A,SL,0.,0,22.,SL,0.,0.,192,0.40); x=pd.Series(P,index=T[E]); S_trio[nome]=x.groupby(x.index.normalize()).sum(); print(nome,round(P.sum()))
N=48; hh=Hs.rolling(N).max().shift(1).values; ll=Ls.rolling(N).min().shift(1).values
ih=Hs.rolling(N).apply(np.argmax,raw=True).shift(1).values; il=Ls.rolling(N).apply(np.argmin,raw=True).shift(1).values
up=ih>il; leg=hh-ll; ok=leg>4*A; lvb=hh-.382*leg; lvs=ll+.382*leg
s=np.zeros(n); s[ok&up&(L<=lvb)&(C>lvb)&(L>ll)]=1; s[ok&~up&(H>=lvs)&(C<lvs)&(H<hh)]=-1; add('FIBO',s,11.)
N=96; hh=Hs.rolling(N).max().shift(1).values; ll=Ls.rolling(N).min().shift(1).values
s=np.zeros(n); s[C>hh]=1; s[C<ll]=-1; s[np.roll(s,1)==s]=0; add('DON96',s,15.)
D=pd.DataFrame(S_trio).fillna(0)
print(D[['NG1_a2200','EMA55','H1_4400','FIBO','DON96']].corr().round(2))
def show(cols):
    t=D[cols].sum(axis=1); eq=t.cumsum(); y=t.groupby(t.index.year).sum(); q=(eq.cummax()-eq).max()
    print(f"{'+'.join(cols):42s} lucro ${t.sum():+6.0f} queda ${q:4.0f} lucro/queda {t.sum()/q:4.1f} anos+ {(y>0).sum()}/7 pior ano ${y.min():+.0f}")
B=['NG1_a2200','EMA55','H1_4400']
for c in (B,B+['FIBO'],B+['DON96'],B+['FIBO','DON96'],['NG1_a2200','H1_4400','DON96'],['NG1_a2200','H1_4400','FIBO']): show(c)
