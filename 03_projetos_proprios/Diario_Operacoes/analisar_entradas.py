import pandas as pd,numpy as np,json,glob,sys
m=pd.read_csv(sys.argv[1]); m['t']=pd.to_datetime(m.datetime,format='%Y.%m.%d %H:%M'); m=m.set_index('t')[['open','high','low','close']]
def rs(r): return m.resample(r,label='left',closed='left').agg({'open':'first','high':'max','low':'min','close':'last'}).dropna()
def bb(d):
    mid=d.close.rolling(20).mean(); sd=d.close.rolling(20).std(ddof=0); d=d.copy(); d['up']=mid+2*sd; d['lo']=mid-2*sd; d['mid']=mid; d['pb']=(d.close-d.lo)/(d.up-d.lo); return d
M15=bb(m); M30=bb(rs('30min')); H1=bb(rs('1h')); H4=rs('4h')
H1['slope']=H1.mid-H1.mid.shift(4)
M15['ema55']=M15.close.ewm(span=55,adjust=False).mean()
H4['t']=np.where(H4.close.ewm(span=50,adjust=False).mean()>H4.close.ewm(span=200,adjust=False).mean(),1,-1)
def last(df,t,col):  # ultima vela FECHADA antes de t
    per=df.index[1]-df.index[0]; s=df[df.index+per<=t]; return s[col].iloc[-1]
rows=[]
for f in sorted(glob.glob(sys.argv[2]+'/*.json')):
    j=json.load(open(f)); d=j.get('data',j) if isinstance(j.get('data'),dict) else j; 
    if not d.get('entrada') or not d.get('data'): continue
    t=pd.Timestamp(d['data'])+pd.Timedelta(hours=5); en=d['entrada']; s=1 if d['direcao']=='compra' else -1
    b=M15[M15.index<=t].iloc[-1]; ok=b.low-1<=en<=b.high+1
    fut=M15[(M15.index>=t.floor('15min'))&(M15.index<t+pd.Timedelta(hours=8))]
    mfe=(fut.high.max()-en if s==1 else en-fut.low.min())*100; mae=(en-fut.low.min() if s==1 else fut.high.max()-en)*100
    # quem chega antes: +1100 ou -1100
    first='-'
    for _,r in fut.iterrows():
        up=(r.high-en)*s*100 if s==1 else (en-r.low)*100; dn=(en-r.low)*100 if s==1 else (r.high-en)*100
        if up>=1100 and dn>=1100: first='ambos'; break
        if up>=1100: first='A FAVOR'; break
        if dn>=1100: first='CONTRA'; break
    pb=[last(x,t,'pb') for x in (M15,M30,H1)]
    def ng1(tt):
        out=[]
        for k in range(1,5):
            tb=tt.floor('15min')-pd.Timedelta(minutes=15*k)
            if tb not in M15.index: continue
            b=M15.loc[tb]; t2=tb+pd.Timedelta(minutes=15)
            def near(df,side):
                x=df[df.index<=tb].iloc[-1]; w=x.up-x.lo
                return b.high>=x.up-0.1*w if side==1 else b.low<=x.lo+0.1*w
            hs=last(H1,t2,'slope'); h4=last(H4,t2,'t')
            if near(M15,1) and near(M30,1) and near(H1,1) and b.close<b.up and hs>0 and h4==1: out.append('C')
            if near(M15,-1) and near(M30,-1) and near(H1,-1) and b.close>b.lo and hs<0 and h4==-1: out.append('V')
        return ''.join(sorted(set(out))) or '-'
    rows.append(dict(data=d['data'][5:].replace('T',' '),dir=d['direcao'][:3],res=d.get('resultado'),preco_ok=ok,
        pbM15=round(pb[0],2),pbM30=round(pb[1],2),pbH1=round(pb[2],2),
        ema55=round((en-last(M15,t,'ema55'))*100*s),H4=('a favor' if last(H4,t,'t')==s else 'CONTRA'),mfe8h=round(mfe),mae8h=round(mae),primeiro_1100=first,NG1=ng1(t)))
r=pd.DataFrame(rows); pd.set_option('display.width',250); print(r.to_string(index=False))
