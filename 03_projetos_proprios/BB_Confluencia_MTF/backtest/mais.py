exec(open('combo.py').read().split("\ntests=")[0])
def rep(lab,sig,sl,a,b):
    r=run(sig,'base',sl,a,b); x=pd.Series(r[:,1],index=T[r[:,0].astype(int)]); eq=x.cumsum(); y=x.groupby(x.index.year).sum()
    tr,te=x[x.index<'2024'],x[x.index>='2024']
    print(f"  {lab:40s} op/mes {len(x)/83:5.1f} | total {x.sum():+6.0f} queda {(eq.cummax()-eq).max():4.0f} | treino {tr.sum():+5.0f} PF {pf(tr):.2f} | teste {te.sum():+5.0f} PF {pf(te):.2f} | anos+ {(y>0).sum()}/7")
# ---- 1: tolerancia maior
print('== 1 Rompimento 3TF (+H4)')
for tolp in (0.10,0.20,0.30,0.40):
    nU=(H>=M15.up.values-tolp*(M15.up.values-M15.lo.values))&(H>=M30.up.values-tolp*(M30.up.values-M30.lo.values))&(H>=H1.up.values-tolp*(H1.up.values-H1.lo.values))
    nL=(L<=M15.lo.values+tolp*(M15.up.values-M15.lo.values))&(L<=M30.lo.values+tolp*(M30.up.values-M30.lo.values))&(L<=H1.lo.values+tolp*(H1.up.values-H1.lo.values))
    s=np.zeros(n,int); s[nU&~nL&(C<M15.up.values)&(h1s>0)]=1; s[nL&~nU&(C>M15.lo.values)&(h1s<0)]=-1
    rep(f'toque {int(tolp*100)}% + H4',filt(s,['tendH4']),11,16,11)
    nU2=(H>=M15.up.values-tolp*(M15.up.values-M15.lo.values))&(H>=H1.up.values-tolp*(H1.up.values-H1.lo.values))
    nL2=(L<=M15.lo.values+tolp*(M15.up.values-M15.lo.values))&(L<=H1.lo.values+tolp*(H1.up.values-H1.lo.values))
    s=np.zeros(n,int); s[nU2&~nL2&(C<M15.up.values)&(h1s>0)]=1; s[nL2&~nU2&(C>M15.lo.values)&(h1s<0)]=-1
    rep(f'so M15+H1, toque {int(tolp*100)}% + H4',filt(s,['tendH4']),11,16,11)
# ---- 2: corpo menor
print('== 2 Correcao')
base2=S['A2_correcao_tendH4_e_H1']
for cb in (0.5,0.4,0.3,0.0):
    F['c']=lambda d,cb=cb:d*body>cb; rep(f'corpo > {cb}',filt(base2,['c']),11,30,15)
# M15 toca banda com tolerancia
for tolp in (0.1,0.2):
    w=M15.up.values-M15.lo.values; s=np.zeros(n,int)
    s[(h4T==1)&(L<=M15.lo.values+tolp*w)&(C>M15.lo.values)&(H1.close.values>H1.mid.values)]=1
    s[(h4T==-1)&(H>=M15.up.values-tolp*w)&(C<M15.up.values)&(H1.close.values<H1.mid.values)]=-1
    F['c']=lambda d:d*body>0.5; rep(f'quase toca ({int(tolp*100)}%) + corpo>0.5',filt(s,['c']),11,30,15)
# ---- 3: varios horarios
print('== 3 Momentum')
for hrs in ([(12,45)],[(12,45),(13,45)],[(8,45),(12,45)],[(8,45),(12,45),(13,45),(14,45)],[(h_,45) for h_ in range(8,17)]):
    s=np.zeros(n,int)
    for hh_,mm_ in hrs:
        at=(hour==hh_)&(minute==mm_); s[at&(mv>0.5*ATR*4)]=1; s[at&(mv<-0.5*ATR*4)]=-1
    rep(f'horarios {[h for h,_ in hrs]} forte+H4',filt(s,['forte','tendH4']),15,22,11)
    rep(f'horarios {[h for h,_ in hrs]} so H4',filt(s,['tendH4']),15,22,11)
