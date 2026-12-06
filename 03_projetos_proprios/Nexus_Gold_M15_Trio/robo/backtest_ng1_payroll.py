exec(open('/home/user/Indicadores-/03_projetos_proprios/Nexus_Gold_M15_Trio/robo/backtest_saidas_ng1.py').read().split("res=[]")[0])
Ts=pd.Series(T)
fri1=(Ts.dt.dayofweek==4)&(Ts.dt.day<=7)
rng=pd.Series(H-L)
# localizar hora do NFP: maior range medio nas primeiras sextas vs outras sextas
t=pd.DataFrame({'r':rng,'hm':Ts.dt.strftime('%H:%M'),'f':fri1,'fr':Ts.dt.dayofweek==4})
a=t[t.f].groupby('hm').r.mean(); b=t[t.fr&~t.f].groupby('hm').r.mean()
print((a/b).sort_values(ascending=False).head(6).round(2))
E,P=eng(s1,O,H,L,C,A,11.,0.,0,16.,11.,0.,0.,192,0.40)
te=T[E]; d=pd.DataFrame({'p':P,'t':te})
d['nfpday']=(te.dayofweek==4)&(te.day<=7)
mins=te.hour*60+te.minute
d['janela']=d.nfpday&(mins>=13*60)&(mins<=18*60)
d['antes']=d.nfpday&(mins<15*60+30)
for lab,m in (('todas',np.ones(len(d),bool)),('dia de payroll',d.nfpday),('  entrada 13h-18h (perto da noticia)',d.janela),('  entrada antes das 15:30 no dia',d.antes),('dias normais',~d.nfpday)):
    x=d.p[m].values; print(f"{lab:40s} n={len(x):4d} PF {pf(x):.2f} media ${x.mean():+.2f} total ${x.sum():+.0f} acerto {(x>0).mean()*100:.0f}%")
# por periodo, so janela
for per,mm in (('20-22',te.year<=2022),('2023',te.year==2023),('24-26',te.year>=2024)):
    x=d.p[d.janela&mm].values; y=d.p[~d.nfpday&mm].values
    print(per,'janela n',len(x),'PF',round(pf(x),2),'| normais PF',round(pf(y),2))
