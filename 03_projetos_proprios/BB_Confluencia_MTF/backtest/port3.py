exec(open('mais.py').read().split("\n# ---- 1")[0])
P={}
s1=filt(S['ROMPIMENTO_3TF_M15_M30_H1'],['tendH4'])
w=M15.up.values-M15.lo.values; s2=np.zeros(n,int)
s2[(h4T==1)&(L<=M15.lo.values+0.2*w)&(C>M15.lo.values)&(H1.close.values>H1.mid.values)]=1
s2[(h4T==-1)&(H>=M15.up.values-0.2*w)&(C<M15.up.values)&(H1.close.values<H1.mid.values)]=-1
s2=filt(s2,['forte'])
s3=np.zeros(n,int)
for hh_ in range(8,17):
    at=(hour==hh_)&(minute==45); s3[at&(mv>0.5*ATR*4)]=1; s3[at&(mv<-0.5*ATR*4)]=-1
s3=filt(s3,['forte','tendH4'])
for k,(s,sl,a,b) in {'1':(s1,11,16,11),'2':(s2,11,30,15),'3':(s3,15,22,11)}.items():
    r=run(s,'base',sl,a,b); x=pd.Series(r[:,1],index=T[r[:,0].astype(int)]); P[k]=x.groupby(x.index.normalize()).sum(); print(k,len(x))
D=pd.DataFrame(P).fillna(0); tot=D.sum(axis=1); eq=tot.cumsum(); y=tot.groupby(tot.index.year).sum().round(0); mo=tot.groupby(tot.index.to_period('M')).sum()
print(f"CARTEIRA: total {tot.sum():+.0f} queda {(eq.cummax()-eq).max():.0f} anos {list(y.astype(int))} meses+ {(mo>0).mean()*100:.0f}% pior mes {mo.min():.0f}")
for a,b in (('1','3'),): t2=D[a]+D[b]; e2=t2.cumsum(); print('1+3:',round(t2.sum()),'queda',round((e2.cummax()-e2).max()))
