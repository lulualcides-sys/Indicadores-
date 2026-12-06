exec(open("backtest_recuo_ema55.py").read().split("\nres=[]")[0])
sl_up=e>np.roll(e,8); sl_dn=e<np.roll(e,8)
fa=pd.Series(H-e).rolling(20).max().values>1.5*A; fb=pd.Series(e-L).rolling(20).max().values>1.5*A
pa=np.roll(L,1)>np.roll(e,1); pbb=np.roll(H,1)<np.roll(e,1)
sig=np.zeros(n,np.int64); sig[sl_up&(L<=e)&(C>e)&fa&pa]=1; sig[sl_dn&(H>=e)&(C<e)&fb&pbb]=-1; sig[(sig!=0)&(sig!=h4T)]=0
S={}
for k,s in (('NG1',s1),('EMA55',sig)):
    E,P=eng(s,O,H,L,C,A,11.,0.,0,16.,11.,0.,0.,192,0.40); x=pd.Series(P,index=T[E]); S[k]=x.groupby(x.index.normalize()).sum()
D=pd.DataFrame(S).fillna(0); print('correlacao diaria',round(D.corr().iloc[0,1],2))
for c in ('NG1','EMA55'):
    t=D[c]; eq=t.cumsum(); print(c,'total',round(t.sum()),'queda',round((eq.cummax()-eq).max()))
t=D.sum(axis=1); eq=t.cumsum(); y=t.groupby(t.index.year).sum().round(0)
print('JUNTOS total',round(t.sum()),'queda',round((eq.cummax()-eq).max()),'por ano',list(y.astype(int)))
