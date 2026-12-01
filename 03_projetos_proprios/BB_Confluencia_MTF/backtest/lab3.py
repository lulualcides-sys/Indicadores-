import pandas as pd, numpy as np, itertools
src=open('lab2.py').read(); exec(src.split("\nS={}")[0]); day=T.normalize(); prevC=np.r_[C[0],C[:-1]]
h4=rs('240min'); 
def alignTF(df,per):
    c=df.copy(); c.index=c.index+pd.Timedelta(per); return c.reindex(T+pd.Timedelta('15min'),method='ffill')
def bbdf(df,nn=20,k=2.0):
    df=df.copy(); mm=df.close.rolling(nn).mean(); sd=df.close.rolling(nn).std(ddof=0)
    df['up']=mm+k*sd; df['mid']=mm; df['lo']=mm-k*sd; df['e50']=ema(df.close.values,50); df['e200']=ema(df.close.values,200); return df
H4=alignTF(bbdf(h4),'240min'); H1=alignTF(bbdf(h),'60min'); M15=bbdf(m)
h4T=np.sign(H4.e50.values-H4.e200.values)
S={}
# A: compra de correcao: tendencia H4, M15 toca banda inferior (BUY) / superior (SELL) e fecha dentro
s=np.zeros(n,int); s[(h4T==1)&(L<=M15.lo.values)&(C>M15.lo.values)]=1; s[(h4T==-1)&(H>=M15.up.values)&(C<M15.up.values)]=-1
S['A_correcao_BB_M15_tendH4']=s
s2=np.where((H1.close.values>H1.mid.values)==(s==1),s,0); S['A2_correcao_tendH4_e_H1']=np.where(((s==1)&(H1.close.values>H1.mid.values))|((s==-1)&(H1.close.values<H1.mid.values)),s,0)
# B: momentum de sessao: as 13:00 UTC entra na direcao do movimento de Londres (07-13h) se forte
lon_open=pd.Series(np.where(hour==7,O,np.nan)).groupby(day).transform('first').values
mv=(C-lon_open)
s=np.zeros(n,int); at=(hour==12)&(minute==45)
s[at&(mv>1.0*ATR*4)]=1; s[at&(mv<-1.0*ATR*4)]=-1; S['B_momentum_Londres_p_NY']=s
s=np.zeros(n,int); s[at&(mv>0.5*ATR*4)]=1; s[at&(mv<-0.5*ATR*4)]=-1; S['B2_momentum_Londres_fraco']=s
# C: abertura NY: rompimento da 1a vela M15 de 13:30 (13:30-13:45) a favor H1
first=pd.Series(np.where((hour==13)&(minute==30),1,0)); 
fh=pd.Series(np.where((hour==13)&(minute==30),H,np.nan)).groupby(day).transform('max').values
fl=pd.Series(np.where((hour==13)&(minute==30),L,np.nan)).groupby(day).transform('max').values
win=(hour>=14)&(hour<17)
s=np.zeros(n,int); s[win&(C>fh)&(prevC<=fh)]=1; s[win&(C<fl)&(prevC>=fl)]=-1
S['C_ORB_NY_1vela']=s; S['C2_ORB_NY_tendH1']=np.where(s==hT,s,0)
# D: Bollinger 3TF alternativo: M15+H1+H4 rompimento (mesma ideia, outros tempos)
tol=lambda df:(df.up.values-df.lo.values)*0.10
nU=(H>=M15.up.values-tol(M15))&(H>=H1.up.values-tol(H1))&(H>=H4.up.values-tol(H4))
nL=(L<=M15.lo.values+tol(M15))&(L<=H1.lo.values+tol(H1))&(L<=H4.lo.values+tol(H4))
h4s=H4.mid.values-pd.Series(H4.mid.values).shift(64).values
s=np.zeros(n,int); s[nU&~nL&(C<M15.up.values)&(h4s>0)]=1; s[nL&~nU&(C>M15.lo.values)&(h4s<0)]=-1
S['D_rompimento_3TF_M15_H1_H4']=s
# E: Inside bar H1 rompida a favor do H4
hh=h.copy(); ib=(hh.high<hh.high.shift())&(hh.low>hh.low.shift()); hh['ibh']=np.where(ib,hh.high,np.nan); hh['ibl']=np.where(ib,hh.low,np.nan)
I=alignTF(hh[['ibh','ibl']],'60min')
s=np.zeros(n,int); s[(C>I.ibh.values)&(h4T==1)]=1; s[(C<I.ibl.values)&(h4T==-1)]=-1; S['E_insidebar_H1_tendH4']=s
# F: MACD H1 cruzamento a favor do H4, entrada M15
mac=ema(h.close.values,12)-ema(h.close.values,26); sg=ema(mac,9); hm=h.copy(); hm['x']=np.sign(mac-sg); hm['xp']=hm.x.shift()
M=alignTF(hm[['x','xp']],'60min'); cross=(M.x.values!=M.xp.values)
s=np.zeros(n,int); s[cross&(M.x.values==1)&(h4T==1)]=1; s[cross&(M.x.values==-1)&(h4T==-1)]=-1; S['F_MACD_H1_tendH4']=s
# G: dia anterior forte -> continuacao na abertura de Londres
dret=(dd:=m.groupby(day).agg(o=('open','first'),c=('close','last'),hi=('high','max'),lo=('low','min')))
strong=((dret.c-dret.o)/(dret.hi-dret.lo)).shift(1).reindex(day).values
s=np.zeros(n,int); at=(hour==7)&(minute==0); s[at&(strong>0.6)]=1; s[at&(strong<-0.6)]=-1; S['G_dia_forte_continua_Londres']=s
rows=[]
grid=[(sl,tp,None,None) for sl,tp in itertools.product((1.0,1.5,2.0,3.0),(1.5,2.0,3.0,4.0))]+[(2.0,None,2.0,1.5),(3.0,None,3.0,2.0)]
for name,sig in S.items():
    for sl_a,tp_a,act,trl in grid:
        r=bt(sig,sl_a,tp_a,act=act,trail=trl)
        a=stats(r,pd.Timestamp('2020'),pd.Timestamp('2024')); b=stats(r,pd.Timestamp('2024'),pd.Timestamp('2027'))
        yrs=[stats(r,pd.Timestamp(str(y)),pd.Timestamp(str(y+1)))[1] for y in range(2020,2027)]
        rows.append(dict(strat=name,sl=sl_a,tp=tp_a,trail=f'{act}/{trl}' if act else '-',n_tr=a[0],usd_tr=round(a[1]),pf_tr=round(a[2],2),n_te=b[0],usd_te=round(b[1]),pf_te=round(b[2],2),anos_pos=sum(y>0 for y in yrs),anos=[round(y) for y in yrs]))
df=pd.DataFrame(rows); df.to_pickle('lab3.pkl')
pd.set_option('display.width',260)
print(df.sort_values('pf_tr',ascending=False).groupby('strat').head(1).to_string(index=False))
x=df[(df.usd_tr>0)&(df.usd_te>0)]; print('positivos treino E teste:',len(x),'de',len(df)); print(x.sort_values('pf_tr',ascending=False).head(15).to_string(index=False))
