# Gera os 3 indicadores a partir de um modelo comum (mesmo painel, mesmas saidas).
COMMON_HEAD = r'''//+------------------------------------------------------------------+
//| %(TITLE)s
//| XAUUSD M15 - sinais so em vela FECHADA (sem repintura).          |
//| Operacao SIMULADA no grafico: nao envia ordens.                  |
//+------------------------------------------------------------------+
#property copyright "Nexus - indicador original (2026)"
#property version   "1.00"
#property description "%(DESC)s"
#property indicator_chart_window
#property indicator_buffers 5
#property indicator_plots   5
#property indicator_label1 "Banda superior M15"
#property indicator_type1  DRAW_LINE
#property indicator_color1 clrDodgerBlue
#property indicator_label2 "Media M15"
#property indicator_type2  DRAW_LINE
#property indicator_color2 clrDarkOrange
#property indicator_label3 "Banda inferior M15"
#property indicator_type3  DRAW_LINE
#property indicator_color3 clrDodgerBlue
#property indicator_label4 "BUY"
#property indicator_type4  DRAW_ARROW
#property indicator_color4 clrLime
#property indicator_width4 1
#property indicator_label5 "SELL"
#property indicator_type5  DRAW_ARROW
#property indicator_color5 clrRed
#property indicator_width5 1

input group "=== Saída (pontos: 100 = 1,00 no preço do ouro) ==="
input int    InpSLPts      = %(SL)d;   // Stop loss (pontos)
input int    InpTP1Pts     = %(TP1)d;   // Primeiro alvo: ao atingir, stop vai para a entrada
input int    InpTrailPts   = %(TR)d;   // Depois do 1º alvo: stop móvel a X pontos (0 = sai no alvo)
input int    InpProtegerPts= %(BE)d;   // Proteger: ao ganhar X pontos, stop vai para a entrada (0 = desligado)
input int    InpMaxBars    = 192;    // Máximo de velas M15 aberta (fecha no preço)
input int    InpCustoPts   = 40;     // Custo estimado por operação (spread+derrapagem)
%(INPUTS)s
input group "=== Exibição ==="
input bool   InpShowBands  = true;   // Mostrar Bandas de Bollinger M15
input bool   InpShowLevels = true;   // Mostrar Entrada / SL / Alvo da operação aberta
input bool   InpShowResult = true;   // Mostrar resultado (+pts / x -pts) em cada seta
input bool   InpPanel      = true;   // Mostrar painel
input int    InpHistBars   = 5000;   // Velas de histórico calculadas
input group "=== Alertas ==="
input bool   InpSound      = true;   // Som no sinal
input string InpSoundFile  = "alert.wav"; // Arquivo de som
input bool   InpAlert      = false;  // Janela de alerta
input bool   InpPush       = false;  // Notificação no celular (MT5 mobile)

double BUp[],BMid[],BLo[],BBuy[],BSell[];
double g_tgt[];   // alvo em preco definido pelo sinal (0 = usar InpTP1Pts)
int hBB15,hBB30,hBB60,hE50,hE200;
string g_prefix; datetime g_lastBar=0, g_lastAlert=0;
int g_green=0,g_red=0,g_neutral=0,g_open=0; double g_net=0;
double g_gp=0,g_gl=0;                 // soma de ganhos / perdas (pts) para o PF
int g_lastDir=0; datetime g_lastSigT=0; // ultimo sinal confirmado
int g_dir=0; double g_en=0,g_sl=0,g_tp=0; bool g_tpLive=false; // operacao aberta

int OnInit()
{
   if(_Period!=PERIOD_M15){ Alert("%(SHORT)s: use no gráfico M15 (testado só em M15)."); return INIT_PARAMETERS_INCORRECT; }
   if(InpSLPts<=0 || InpTP1Pts<=0 || InpTrailPts<0 || InpMaxBars<1) return INIT_PARAMETERS_INCORRECT;
   SetIndexBuffer(0,BUp); SetIndexBuffer(1,BMid); SetIndexBuffer(2,BLo); SetIndexBuffer(3,BBuy); SetIndexBuffer(4,BSell);
   for(int p=0;p<5;p++) PlotIndexSetDouble(p,PLOT_EMPTY_VALUE,EMPTY_VALUE);
   PlotIndexSetInteger(3,PLOT_ARROW,233); PlotIndexSetInteger(4,PLOT_ARROW,234);
   PlotIndexSetInteger(3,PLOT_ARROW_SHIFT,14);    // seta de compra logo abaixo da minima (pixels)
   PlotIndexSetInteger(4,PLOT_ARROW_SHIFT,-14);   // seta de venda logo acima da maxima (pixels)
   hBB15=iBands(_Symbol,PERIOD_M15,20,0,2.0,PRICE_CLOSE);
   hBB30=iBands(_Symbol,PERIOD_M30,20,0,2.0,PRICE_CLOSE);
   hBB60=iBands(_Symbol,PERIOD_H1 ,20,0,2.0,PRICE_CLOSE);
   hE50 =iMA(_Symbol,PERIOD_H4,50 ,0,MODE_EMA,PRICE_CLOSE);
   hE200=iMA(_Symbol,PERIOD_H4,200,0,MODE_EMA,PRICE_CLOSE);
   if(hBB15==INVALID_HANDLE||hBB30==INVALID_HANDLE||hBB60==INVALID_HANDLE||hE50==INVALID_HANDLE||hE200==INVALID_HANDLE) return INIT_FAILED;
   g_prefix="%(PFX)s_"+IntegerToString((long)ChartID())+"_";
   g_lastBar=0; g_lastAlert=0; g_lastDir=0; g_lastSigT=0; g_dir=0;   // ao mudar configuracao: recalcula e redesenha tudo
   EventSetTimer(1);
   IndicatorSetString(INDICATOR_SHORTNAME,"%(SHORT)s");
   return INIT_SUCCEEDED;
}
void OnDeinit(const int r)
{
   IndicatorRelease(hBB15);IndicatorRelease(hBB30);IndicatorRelease(hBB60);IndicatorRelease(hE50);IndicatorRelease(hE200);
   EventKillTimer();
   ObjectsDeleteAll(0,g_prefix);
}
//--- ultima vela FECHADA de tf no instante 'at'
int ClosedShift(ENUM_TIMEFRAMES tf,datetime at)
{
   int s=iBarShift(_Symbol,tf,at-1,false); if(s<0) return -1;
   if(iTime(_Symbol,tf,s)+PeriodSeconds(tf)>at) s++;
   return s;
}
double Buf(int h,int buf,int shift){ double a[1]; if(shift<0||CopyBuffer(h,buf,shift,1,a)!=1) return EMPTY_VALUE; return a[0]; }
//--- bandas (0 media,1 sup,2 inf) da ultima vela fechada de tf em 'at'
bool BandsAt(int h,ENUM_TIMEFRAMES tf,datetime at,double &up,double &mid,double &lo)
{
   int s=ClosedShift(tf,at); mid=Buf(h,0,s); up=Buf(h,1,s); lo=Buf(h,2,s);
   return (mid!=EMPTY_VALUE && up!=EMPTY_VALUE && lo!=EMPTY_VALUE && up>lo);
}
//--- tendencia H4: +1 EMA50>EMA200, -1 abaixo, 0 sem dado
int TrendH4(datetime at)
{
   int s=ClosedShift(PERIOD_H4,at); double a=Buf(hE50,0,s), b=Buf(hE200,0,s);
   if(a==EMPTY_VALUE||b==EMPTY_VALUE) return 0; return a>b?1:(a<b?-1:0);
}
double Body(const double o,const double h,const double l,const double c){ double r=h-l; return r>0?(c-o)/r:0; }
'''

COMMON_TAIL = r'''
void Txt(const string id,datetime t,double price,string label,color c,int size=8)
{
   string n=g_prefix+id; ObjectDelete(0,n);
   if(!ObjectCreate(0,n,OBJ_TEXT,0,t,price)) return;
   ObjectSetString(0,n,OBJPROP_TEXT,label); ObjectSetString(0,n,OBJPROP_FONT,"Tahoma");
   ObjectSetInteger(0,n,OBJPROP_FONTSIZE,size); ObjectSetInteger(0,n,OBJPROP_COLOR,c);
   ObjectSetInteger(0,n,OBJPROP_ANCHOR,(StringFind(id,"R_")==0||id=="L_ABERTO")?ANCHOR_CENTER:ANCHOR_LEFT); ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
}
//--- trajeto da operacao: linha pontilhada da entrada ate a saida + pontos nas duas pontas
void TradePath(const string id,datetime t1,double p1,datetime t2,double p2,color c)
{
   string tip="Entrada "+DoubleToString(p1,_Digits)+" | Saida "+DoubleToString(p2,_Digits);
   string n=g_prefix+id+"_LN"; ObjectDelete(0,n);
   if(ObjectCreate(0,n,OBJ_TREND,0,t1,p1,t2,p2))
   {  ObjectSetInteger(0,n,OBJPROP_COLOR,c); ObjectSetInteger(0,n,OBJPROP_STYLE,STYLE_DOT); ObjectSetInteger(0,n,OBJPROP_WIDTH,1);
      ObjectSetInteger(0,n,OBJPROP_RAY_RIGHT,false); ObjectSetInteger(0,n,OBJPROP_RAY_LEFT,false);
      ObjectSetInteger(0,n,OBJPROP_HIDDEN,true); ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false); ObjectSetInteger(0,n,OBJPROP_BACK,true);
      ObjectSetString(0,n,OBJPROP_TOOLTIP,tip); }
   for(int k=0;k<2;k++)
   {  string m=g_prefix+id+(k==0?"_IN":"_OUT"); ObjectDelete(0,m);
      if(!ObjectCreate(0,m,OBJ_ARROW,0,(k==0?t1:t2),(k==0?p1:p2))) continue;
      ObjectSetInteger(0,m,OBJPROP_ARROWCODE,159); ObjectSetInteger(0,m,OBJPROP_COLOR,(k==0?clrSilver:c));
      ObjectSetInteger(0,m,OBJPROP_WIDTH,1); ObjectSetInteger(0,m,OBJPROP_ANCHOR,ANCHOR_CENTER);
      ObjectSetInteger(0,m,OBJPROP_HIDDEN,true); ObjectSetInteger(0,m,OBJPROP_SELECTABLE,false);
      ObjectSetString(0,m,OBJPROP_TOOLTIP,tip); }
}
void Lvl(const string id,datetime a,datetime b,double price,color c,ENUM_LINE_STYLE st)
{
   string n=g_prefix+id; ObjectDelete(0,n);
   if(!ObjectCreate(0,n,OBJ_TREND,0,a,price,b,price)) return;
   ObjectSetInteger(0,n,OBJPROP_COLOR,c); ObjectSetInteger(0,n,OBJPROP_STYLE,st);
   ObjectSetInteger(0,n,OBJPROP_RAY_RIGHT,false); ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
}
//--- Painel padrao (estilo NQ HULL21): canto superior esquerdo, fundo escuro, rotulo | valor.
void PLabel(const string key,int x,int y,const string txt,color c,int size=9,const string font="Segoe UI",ENUM_ANCHOR_POINT anc=ANCHOR_LEFT_UPPER)
{
   string n=g_prefix+"P_"+key;
   if(ObjectFind(0,n)<0)
   {
      ObjectCreate(0,n,OBJ_LABEL,0,0,0);
      ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_UPPER);
      ObjectSetInteger(0,n,OBJPROP_HIDDEN,true); ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,n,OBJPROP_BACK,false);
   }
   ObjectSetInteger(0,n,OBJPROP_ANCHOR,anc);
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,x); ObjectSetInteger(0,n,OBJPROP_YDISTANCE,y);
   ObjectSetString(0,n,OBJPROP_FONT,font); ObjectSetInteger(0,n,OBJPROP_FONTSIZE,size);
   ObjectSetInteger(0,n,OBJPROP_COLOR,c); ObjectSetString(0,n,OBJPROP_TEXT,txt);
}
void PBox(const string key,int x,int y,int w,int h,color bg,color border)
{
   string n=g_prefix+"P_"+key;
   if(ObjectFind(0,n)<0)
   {
      ObjectCreate(0,n,OBJ_RECTANGLE_LABEL,0,0,0);
      ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_UPPER); ObjectSetInteger(0,n,OBJPROP_BORDER_TYPE,BORDER_FLAT);
      ObjectSetInteger(0,n,OBJPROP_HIDDEN,true); ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
   }
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,x); ObjectSetInteger(0,n,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,n,OBJPROP_XSIZE,w); ObjectSetInteger(0,n,OBJPROP_YSIZE,h);
   ObjectSetInteger(0,n,OBJPROP_BGCOLOR,bg); ObjectSetInteger(0,n,OBJPROP_COLOR,border);
}
string Sgn(double v){ int r=(int)MathRound(v); return (r>0?"+":"")+IntegerToString(r); }
void DrawPanel()
{
   const int W=250, RH=19, Y=24;
   int cw=(int)ChartGetInteger(0,CHART_WIDTH_IN_PIXELS);
   const int X=MathMax(0,cw-W-12), LX=X+12, VX=X+112;   // lado direito (largura ja exclui a escala de precos)
   const color BG=C'22,24,30', LINE=C'55,60,70', LBL=C'150,155,165', TXT=clrWhite;
   PBox("BG",X,Y,W,12+RH*11,BG,LINE);
   // titulo: nome + simbolo + tempo grafico
   PLabel("T1",LX,Y+8,"%(PANEL)s",TXT,10,"Segoe UI Semibold");
   PLabel("T2",X+W-10,Y+11,_Symbol+"  "+StringSubstr(EnumToString(_Period),7),LBL,8,"Segoe UI",ANCHOR_RIGHT_UPPER);
   PBox("SEP0",X+8,Y+8+RH+6,W-16,1,LINE,LINE);
   int y=Y+12+RH+4;
   // tendencia H4 (EMA50 x EMA200; diferenca < 0,2% = lateral)
   int s4=ClosedShift(PERIOD_H4,TimeCurrent()+1); double a=Buf(hE50,0,s4), b=Buf(hE200,0,s4);
   string tt="—"; color tc=LBL;
   if(a!=EMPTY_VALUE && b!=EMPTY_VALUE && b>0)
   { if(MathAbs(a-b)/b<0.002){ tt="LATERAL"; tc=clrGold; } else if(a>b){ tt="ALTA"; tc=clrLime; } else { tt="BAIXA"; tc=clrRed; } }
   PLabel("L1",LX,y,"Tendência",LBL); PLabel("V1",VX,y,tt,tc); y+=RH;
   string st="—"; color sc=LBL;
   if(g_lastDir!=0){ st=(g_lastDir==1?"COMPRA  ":"VENDA  ")+TimeToString(g_lastSigT,TIME_MINUTES); sc=(g_lastDir==1?clrLime:clrRed); }
   PLabel("L2",LX,y,"Sinal",LBL); PLabel("V2",VX,y,st,sc); y+=RH;
   bool op=(g_dir!=0);
   PLabel("L3",LX,y,"Entrada",LBL); PLabel("V3",VX,y,op?DoubleToString(g_en,_Digits):"—",TXT); y+=RH;
   PLabel("L4",LX,y,"Stop",LBL);    PLabel("V4",VX,y,op?DoubleToString(g_sl,_Digits):"—",clrRed); y+=RH;
   PLabel("L5",LX,y,"Alvo",LBL);    PLabel("V5",VX,y,(op&&g_tpLive)?DoubleToString(g_tp,_Digits):(op?"stop móvel":"—"),clrLime); y+=RH;
   string ag="sem posição"; color ac=LBL;
   if(op){ double px=(g_dir==1?SymbolInfoDouble(_Symbol,SYMBOL_BID):SymbolInfoDouble(_Symbol,SYMBOL_ASK));
           double p=g_dir*(px-g_en)/_Point; ag=Sgn(p)+" pts"; ac=(p>=0?clrLime:clrRed); }
   PLabel("L6",LX,y,"Agora",LBL); PLabel("V6",VX,y,ag,ac); y+=RH;
   PBox("SEP1",X+8,y+2,W-16,1,LINE,LINE); y+=8;
   PLabel("L7",LX,y,"Pontos",LBL); PLabel("V7",VX,y,Sgn(g_net)+" pts",(g_net>=0?clrLime:clrRed)); y+=RH;
   int tot=g_green+g_red+g_neutral;
   string pf=(g_gl>0?DoubleToString(g_gp/g_gl,2):"—")+"  |  "+(tot>0?IntegerToString((int)MathRound(100.0*g_green/tot))+"%":"—");
   PLabel("L8",LX,y,"PF / acerto",LBL); PLabel("V8",VX,y,pf,TXT); y+=RH;
   int rem=(int)(iTime(_Symbol,_Period,0)+PeriodSeconds()-TimeCurrent()); if(rem<0) rem=0;
   string cd=(rem>=3600?StringFormat("%d:%02d:%02d",rem/3600,(rem%3600)/60,rem%60):StringFormat("%02d:%02d",rem/60,rem%60));
   PLabel("L9",LX,y,"Candle fecha",LBL); PLabel("V9",VX,y,cd,TXT);
}
void OnTimer(){ if(InpPanel){ DrawPanel(); ChartRedraw(0); } }
void OnChartEvent(const int id,const long &lp,const double &dp,const string &sp){ if(id==CHARTEVENT_CHART_CHANGE && InpPanel){ DrawPanel(); ChartRedraw(0); } }

//--- Simulacao: entrada na abertura da vela seguinte ao sinal; SL fixo; no 1o alvo o stop vai
//--- para a entrada e passa a seguir o preco a InpTrailPts. Vela que toca stop e alvo = stop (conservador).
void Simulate(const int total,const datetime &time[],const double &open[],const double &high[],
              const double &low[],const double &close[])
{
   ObjectsDeleteAll(0,g_prefix+"R_"); ObjectsDeleteAll(0,g_prefix+"L_");
   g_green=g_red=g_neutral=g_open=0; g_net=0; g_gp=0; g_gl=0; g_dir=0;
   int i=MathMax(1,total-InpHistBars);
   while(i<total-1)
   {
      int d=(BBuy[i]!=EMPTY_VALUE)?1:((BSell[i]!=EMPTY_VALUE)?-1:0);
      if(d==0){ i++; continue; }
      int e=i+1; double en=open[e], sl=en-d*InpSLPts*_Point, tp1=en+d*InpTP1Pts*_Point, best=en;
      if(i<ArraySize(g_tgt) && g_tgt[i]>0) tp1=g_tgt[i];
      if((tp1-en)*d<=0){ i++; continue; }
      bool hit=false, closed=false; double res=0; int j=e;
      for(; j<total-1; j++)
      {
         if(d==1 ? low[j]<=sl : high[j]>=sl){ res=d*(sl-en); closed=true; break; }
         if(!hit && (d==1 ? high[j]>=tp1 : low[j]<=tp1)){ if(InpTrailPts==0){ res=d*(tp1-en); closed=true; break; } hit=true; if((en-sl)*d>0) sl=en; }
         best = d==1 ? MathMax(best,high[j]) : MathMin(best,low[j]);
         if(InpProtegerPts>0 && d*(best-en)>=InpProtegerPts*_Point && (en-sl)*d>0) sl=en;   // protege na entrada
         if(hit){ double ns=best-d*InpTrailPts*_Point; if((ns-sl)*d>0) sl=ns; }
         if(j-e+1>=InpMaxBars){ res=d*(close[j]-en); closed=true; break; }
      }
      string id=IntegerToString((long)time[i]);
      if(closed)
      {
         double pts=res/_Point-InpCustoPts; g_net+=pts; if(pts>0) g_gp+=pts; else g_gl-=pts; int r=(int)MathRound(pts);
         if(r>0) g_green++; else if(r<0) g_red++; else g_neutral++;
         if(InpShowResult)
         {
            double y = d==1 ? low[i]-_Point*350 : high[i]+_Point*350;
            Txt("R_"+id,time[i],y,(r>0?"+":"")+IntegerToString(r)+" pts",(r>0?clrLimeGreen:(r<0?clrRed:clrSilver)));
            TradePath("R_"+id,time[e],en,time[j],en+d*res,(r>0?clrLimeGreen:clrRed));
            ObjectSetString(0,g_prefix+"R_"+id,OBJPROP_TOOLTIP,(d==1?"COMPRA ":"VENDA ")+DoubleToString(en,_Digits)+" -> "+DoubleToString(en+d*res,_Digits)+" | maximo a favor "+IntegerToString((int)MathRound(d*(best-en)/_Point))+" pts");
         }
         for(int k=i+1;k<=j && k<total;k++){ BBuy[k]=EMPTY_VALUE; BSell[k]=EMPTY_VALUE; }   // sinais durante a operacao: sem seta
         i=j+1;
      }
      else
      {
         for(int k=i+1;k<total;k++){ BBuy[k]=EMPTY_VALUE; BSell[k]=EMPTY_VALUE; }
         g_open=1; g_dir=d; g_en=en; g_sl=sl; g_tp=tp1; g_tpLive=!hit;
         if(InpShowLevels)
         {
            datetime end=time[total-1]+PeriodSeconds()*6;
            int slp=(int)MathRound(d*(sl-en)/_Point), tpp=(int)MathRound(d*(tp1-en)/_Point);
            Lvl("L_ENT",time[e],end,en,clrSilver,STYLE_DOT);
            Lvl("L_SL",time[e],end,sl,clrRed,STYLE_SOLID);
            Txt("L_TENT",time[e],en,(d==1?"COMPRA ":"VENDA ")+DoubleToString(en,_Digits),clrSilver);
            Txt("L_TSL",end,sl,(hit?"STOP MÓVEL ":"SL ")+DoubleToString(sl,_Digits)+"  "+(slp>0?"+":"")+IntegerToString(slp),clrRed);
            if(!hit){ Lvl("L_TP1",time[e],end,tp1,clrLime,STYLE_SOLID);
                      Txt("L_TTP1",end,tp1,"ALVO "+DoubleToString(tp1,_Digits)+"  +"+IntegerToString(tpp),clrLime); }
            Txt("L_ABERTO",time[i],(d==1?low[i]-_Point*350:high[i]+_Point*350),"aberto",clrSilver);
         }
         break;
      }
   }
}

int OnCalculate(const int total,const int prev,const datetime &time[],const double &open[],
                const double &high[],const double &low[],const double &close[],
                const long &tv[],const long &vol[],const int &spr[])
{
   if(BarsCalculated(hBB15)<21||BarsCalculated(hBB30)<21||BarsCalculated(hBB60)<21||BarsCalculated(hE200)<201) return 0;
   int start=(prev>0)?prev-1:MathMax(30,total-InpHistBars);
   if(prev==0)
   {
      ArrayInitialize(BBuy,EMPTY_VALUE); ArrayInitialize(BSell,EMPTY_VALUE);
      ArrayInitialize(BUp,EMPTY_VALUE); ArrayInitialize(BMid,EMPTY_VALUE); ArrayInitialize(BLo,EMPTY_VALUE);
   }
   if(ArraySize(g_tgt)<total){ int old=ArraySize(g_tgt); ArrayResize(g_tgt,total); for(int q=old;q<total;q++) g_tgt[q]=0; }
   for(int i=start;i<total;i++)
   {
      g_tgt[i]=0;
      BBuy[i]=EMPTY_VALUE; BSell[i]=EMPTY_VALUE;
      double u,m,l;
      if(InpShowBands && BandsAt(hBB15,PERIOD_M15,time[i]+PeriodSeconds(),u,m,l) && i<total-1){ BUp[i]=u; BMid[i]=m; BLo[i]=l; }
      else { BUp[i]=BMid[i]=BLo[i]=EMPTY_VALUE; }
      if(i>=total-1) continue;                         // so vela fechada
      int d=Signal(i,time,open,high,low,close);
      if(d!=0){ g_lastDir=d; g_lastSigT=time[i]+PeriodSeconds(); }
      if(d==1)  BBuy[i]=low[i];
      if(d==-1) BSell[i]=high[i];
      if(d!=0 && g_dir==0 && i==total-2 && prev>0 && time[i]!=g_lastAlert)
      {
         g_lastAlert=time[i];
         string msg=StringFormat("%(SHORT)s %%s %%s - entrada na abertura da próxima vela",_Symbol,d==1?"BUY":"SELL");
         if(InpSound) PlaySound(InpSoundFile);
         if(InpAlert) Alert(msg);
         if(InpPush)  SendNotification(msg);
      }
   }
   if(prev==0) g_lastBar=0;                          // recarga do historico: redesenha operacoes antigas
   if(time[total-1]!=g_lastBar){ g_lastBar=time[total-1]; Simulate(total,time,open,high,low,close); }
   if(InpPanel) DrawPanel();
   ChartRedraw(0);
   return total;
}
'''

S1 = dict(BE=0, PANEL="NG1 ROMPIMENTO 3TF", TITLE="NEXUS GOLD 1 - ROMPIMENTO 3TF (Bollinger M15+M30+H1, a favor do H4)   |",
  DESC="Rompimento nas bandas M15/M30/H1 a favor do H1 e do H4. SL 1100, alvo 1 1600, móvel 1100",
  SHORT="Nexus Gold 1 Rompimento 3TF", PFX="NG1", SL=1100, TP1=1600, TR=1100,
  INPUTS='''input group "=== Sinal ==="
input double InpNearPct    = 10.0;   // Distância máx. da banda para contar como toque (% da largura)
input bool   InpFiltroH4   = true;   // Só a favor da tendência H4 (EMA50 x EMA200) - testado''',
  SIGNAL=r'''
//--- BUY: vela M15 fechada chega perto da banda SUPERIOR de M15, M30 e H1, fecha DENTRO da banda M15,
//--- media H1 subindo vs 4h antes e (opcional) H4 em alta. SELL = espelho.
int Signal(const int i,const datetime &time[],const double &open[],const double &high[],const double &low[],const double &close[])
{
   datetime at=time[i]+PeriodSeconds();
   double u[3],m[3],l[3];
   if(!BandsAt(hBB15,PERIOD_M15,at,u[0],m[0],l[0])) return 0;
   if(!BandsAt(hBB30,PERIOD_M30,at,u[1],m[1],l[1])) return 0;
   if(!BandsAt(hBB60,PERIOD_H1 ,at,u[2],m[2],l[2])) return 0;
   bool nU=true,nL=true;
   for(int k=0;k<3;k++){ double t=(u[k]-l[k])*InpNearPct/100.0; if(high[i]<u[k]-t) nU=false; if(low[i]>l[k]+t) nL=false; }
   double u4,m4,l4; if(!BandsAt(hBB60,PERIOD_H1,at-4*3600,u4,m4,l4)) return 0;
   int tr=TrendH4(at);
   if(nU && !nL && close[i]<u[0] && m[2]>m4 && (!InpFiltroH4 || tr==1))  return 1;
   if(nL && !nU && close[i]>l[0] && m[2]<m4 && (!InpFiltroH4 || tr==-1)) return -1;
   return 0;
}''')

S2 = dict(BE=2200, PANEL="NG2 CORREÇÃO", TITLE="NEXUS GOLD 2 - CORRECAO NA BANDA (M15 a favor de H4 e H1)              |",
  DESC="Correção na banda M15 (toque até 20%) a favor de H4 e H1 com candle forte. SL 1100, alvo 1 3000, móvel 1500",
  SHORT="Nexus Gold 2 Correcao", PFX="NG2", SL=1100, TP1=3000, TR=1500,
  INPUTS='''input group "=== Sinal ==="
input double InpTolPct     = 20.0;   // Toque: até X% da largura da banda (0 = toque exato) - testado 20
input double InpCorpoMin   = 0.50;   // Corpo mínimo da vela do sinal (fração da vela) - testado 0,50''',
  SIGNAL=r'''
//--- BUY: H4 em alta (EMA50>EMA200), ultima H1 fechada acima da media H1, vela M15 toca a banda INFERIOR
//--- do M15, fecha DENTRO dela, e e uma vela forte de alta (corpo >= InpCorpoMin). SELL = espelho.
int Signal(const int i,const datetime &time[],const double &open[],const double &high[],const double &low[],const double &close[])
{
   datetime at=time[i]+PeriodSeconds();
   double u,m,l,uh,mh,lh;
   if(!BandsAt(hBB15,PERIOD_M15,at,u,m,l)) return 0;
   if(!BandsAt(hBB60,PERIOD_H1,at,uh,mh,lh)) return 0;
   double ch=iClose(_Symbol,PERIOD_H1,ClosedShift(PERIOD_H1,at));
   int tr=TrendH4(at); double b=Body(open[i],high[i],low[i],close[i]);
   double tol=(u-l)*InpTolPct/100.0;
   if(tr==1  && low[i]<=l+tol  && close[i]>l && ch>mh && b>=InpCorpoMin)  return 1;
   if(tr==-1 && high[i]>=u-tol && close[i]<u && ch<mh && b<=-InpCorpoMin) return -1;
   return 0;
}''')

S3 = dict(BE=0, PANEL="NG3 MOMENTUM", TITLE="NEXUS GOLD 3 - MOMENTUM LONDRES -> NOVA YORK                         |",
  DESC="De 08:45 a 16:45 UTC segue o movimento desde a abertura de Londres, com candle forte e H4. SL 1500, alvo 1 2200, móvel 1100",
  SHORT="Nexus Gold 3 Momentum Londres-NY", PFX="NG3", SL=1500, TP1=2200, TR=1100,
  INPUTS='''input group "=== Sinal ==="
input int    InpGMT        = 2;      // Fuso do servidor da corretora (GMT+X). Confira no relógio do MT5!
input int    InpHoraIni    = 8;      // Primeira checagem (hora UTC, vela das HH:45) - testado 8
input int    InpHoraFim    = 16;     // Última checagem (hora UTC, vela das HH:45) - testado 16
input double InpMoveATR    = 0.5;    // Movimento mínimo desde Londres (x ATR M15 x 4)
input double InpCorpoMin   = 0.50;   // Corpo mínimo da vela das 12:45 UTC (fração)
input bool   InpFiltroH4   = true;   // Só a favor da tendência H4 - testado''',
  SIGNAL=r'''
//--- Velas M15 das HH:45 UTC entre InpHoraIni e InpHoraFim. Movimento = fechamento - abertura da vela das 07:00 UTC.
//--- BUY se subiu mais que InpMoveATR*ATR(14)*4, vela forte de alta e (opcional) H4 em alta. SELL = espelho.
int Signal(const int i,const datetime &time[],const double &open[],const double &high[],const double &low[],const double &close[])
{
   if(i<20) return 0;
   datetime utc=time[i]-InpGMT*3600;
   MqlDateTime t; TimeToStruct(utc,t);
   if(t.min!=45 || t.hour<InpHoraIni || t.hour>InpHoraFim) return 0;
   // abertura da vela das 07:00 UTC do mesmo dia (procura para tras ate 24 velas)
   double lon=0;
   for(int k=i;k>=MathMax(0,i-60);k--)
   {
      MqlDateTime q; TimeToStruct(time[k]-InpGMT*3600,q);
      if(q.day!=t.day) break;
      if(q.hour==7 && q.min==0){ lon=open[k]; break; }
   }
   if(lon<=0) return 0;
   double atr=0; for(int k=i-13;k<=i;k++) atr+=MathMax(high[k]-low[k],MathMax(MathAbs(high[k]-close[k-1]),MathAbs(low[k]-close[k-1]))); atr/=14.0;
   double mv=close[i]-lon, b=Body(open[i],high[i],low[i],close[i]);
   int tr=TrendH4(time[i]+PeriodSeconds());
   if(mv> InpMoveATR*atr*4 && b>= InpCorpoMin && (!InpFiltroH4 || tr==1))  return 1;
   if(mv<-InpMoveATR*atr*4 && b<=-InpCorpoMin && (!InpFiltroH4 || tr==-1)) return -1;
   return 0;
}''')


S4 = dict(BE=0, PANEL="NG4 BUSCA H1", TITLE="NEXUS GOLD 4 - BUSCA H1 (M15+M30 na banda, H1 ainda nao, a favor do H4)   |",
  DESC="M15 e M30 tocam a banda, H1 ainda longe (>=1100 pts), H4 a favor: entra buscando a banda do H1. SL 1300",
  SHORT="Nexus Gold 4 Busca H1", PFX="NG4", SL=1300, TP1=1100, TR=0, ALVOTXT='"banda H1"',
  INPUTS='''input group "=== Sinal ==="
input int    InpDistMinPts = 1100;   // Distância mínima até a banda do H1 (pontos) - testado 1100
input bool   InpFiltroH4   = true;   // Só a favor da tendência H4 (EMA50 x EMA200) - testado''',
  SIGNAL=r'''
//--- SELL: vela M15 fechada toca a banda INFERIOR do M15 e do M30, mas ainda NAO tocou a do H1,
//--- que esta a >= InpDistMinPts; H4 em baixa. Alvo = banda inferior do H1 no sinal. BUY = espelho.
int Signal(const int i,const datetime &time[],const double &open[],const double &high[],const double &low[],const double &close[])
{
   datetime at=time[i]+PeriodSeconds();
   double u15,m15,l15,u30,m30,l30,u60,m60,l60;
   if(!BandsAt(hBB15,PERIOD_M15,at,u15,m15,l15)) return 0;
   if(!BandsAt(hBB30,PERIOD_M30,at,u30,m30,l30)) return 0;
   if(!BandsAt(hBB60,PERIOD_H1 ,at,u60,m60,l60)) return 0;
   bool sell = low[i]<=l15 && low[i]<=l30 && low[i]>l60;
   bool buy  = high[i]>=u15 && high[i]>=u30 && high[i]<u60;
   if(buy==sell) return 0;
   int tr=TrendH4(at); double dmin=InpDistMinPts*_Point;
   if(sell && close[i]-l60>=dmin && (!InpFiltroH4 || tr==-1)){ g_tgt[i]=l60; return -1; }
   if(buy  && u60-close[i]>=dmin && (!InpFiltroH4 || tr==1)) { g_tgt[i]=u60; return 1; }
   return 0;
}''')

S5 = dict(BE=0, PANEL="NG5 BOS", TITLE="NEXUS GOLD 5 - BOS ESTRUTURA (quebra a favor da estrutura, swing 10)      |",
  DESC="Quebra de estrutura (BOS) a favor da tendência de topos/fundos, volatilidade alta e RSI. SL 1500, alvo 1 6000, móvel 1500",
  SHORT="Nexus Gold 5 BOS Estrutura", PFX="NG5", SL=1500, TP1=6000, TR=1500,
  INPUTS='''input group "=== Sinal ==="
input int    InpSwing      = 10;     // Velas de cada lado para confirmar topo/fundo - testado 10
input bool   InpFiltroVol  = true;   // Só com volatilidade (ATR) acima da mediana - testado
input bool   InpFiltroRSI  = true;   // RSI(14) acima de 50 para BUY / abaixo para SELL - testado''',
  SIGNAL=r'''
bool IsPivotHigh(const double &high[],int j,int k,int total){ if(j-k<0||j+k>=total) return false; for(int q=j-k;q<=j+k;q++) if(high[q]>high[j]) return false; return true; }
bool IsPivotLow (const double &low[], int j,int k,int total){ if(j-k<0||j+k>=total) return false; for(int q=j-k;q<=j+k;q++) if(low[q]<low[j])  return false; return true; }
double RSIat(const double &close[],int i){ double up=0,dn=0; if(i<200) return 50;
   for(int q=i-199;q<=i;q++){ double ch=close[q]-close[q-1]; double u=ch>0?ch:0, d=ch<0?-ch:0; up+=(u-up)/14.0; dn+=(d-dn)/14.0; }
   return dn<=0?100:100-100/(1+up/dn); }
double ATRat(const double &high[],const double &low[],const double &close[],int i){ double a=0; for(int q=i-13;q<=i;q++) a+=MathMax(high[q]-low[q],MathMax(MathAbs(high[q]-close[q-1]),MathAbs(low[q]-close[q-1]))); return a/14.0; }
//--- BOS: fecha acima do ultimo topo confirmado com topos e fundos subindo (estrutura de alta) -> BUY.
//--- Topo/fundo so conta InpSwing velas depois de formado (sem olhar o futuro). SELL = espelho.
int Signal(const int i,const datetime &time[],const double &open[],const double &high[],const double &low[],const double &close[])
{
   int k=InpSwing, total=ArraySize(close); if(i<300) return 0;
   double LH=0,PH=0,LL=0,PL=0; int nh=0,nl=0;
   for(int j=i-k;j>=MathMax(k,i-600) && (nh<2||nl<2);j--)
   {
      if(nh<2 && IsPivotHigh(high,j,k,i+1)){ if(nh==0) LH=high[j]; else PH=high[j]; nh++; }
      if(nl<2 && IsPivotLow(low,j,k,i+1))  { if(nl==0) LL=low[j];  else PL=low[j];  nl++; }
   }
   if(nh<2||nl<2) return 0;
   bool upS=(LL>PL && LH>PH), dnS=(LL<PL && LH<PH);
   int d=0;
   if(close[i]>LH && close[i-1]<=LH && upS) d=1;
   if(close[i]<LL && close[i-1]>=LL && dnS) d=-1;
   if(d==0) return 0;
   if(InpFiltroRSI){ double r=RSIat(close,i); if(d==1 && r<=50) return 0; if(d==-1 && r>=50) return 0; }
   if(InpFiltroVol)
   {  double now=ATRat(high,low,close,i), arr[]; int m=0, lb=MathMin(2000,i-20); ArrayResize(arr,lb);
      for(int q=0;q<lb;q+=1) arr[m++]=ATRat(high,low,close,i-q); ArraySort(arr);
      if(now<=arr[m/2]) return 0; }
   return d;
}''')

import os
import sys
OUT='v1.00' if len(sys.argv)<2 else sys.argv[1]
ALL=[('Nexus_Gold_1_Rompimento_3TF.mq5',S1),('Nexus_Gold_2_Correcao_Banda.mq5',S2),('Nexus_Gold_3_Momentum_Londres_NY.mq5',S3),('Nexus_Gold_4_Busca_H1.mq5',S4),('Nexus_Gold_5_BOS_Estrutura.mq5',S5)]
JOB=ALL[:3] if OUT=='v1.00' else (ALL[3:] if OUT=='novos_v1.00' else ALL)
os.makedirs(OUT,exist_ok=True)
for f,s in JOB:
    head=COMMON_HEAD%s
    tail=COMMON_TAIL.replace('%(PANEL)s',s['PANEL']).replace('%(SHORT)s',s['SHORT']).replace('%(ALVOTXT)s',s.get('ALVOTXT','IntegerToString(InpTP1Pts)')).replace('%%','%')
    open(os.path.join(OUT,f),'w',encoding='utf-8-sig' if OUT=='v1.10' else 'utf-8').write(head+s['SIGNAL']+'\n'+tail)
    print('ok',f)
