//+------------------------------------------------------------------+
//| NEXUS MOVING AVERAGE 12/6 - v1.12 bolinha de saida simples       |
//| Base: sinais da v1.10 preservados; sem paridade oficial MT5  |
//| Research-only. No orders. TP/SL optional virtual simulation.     |
//+------------------------------------------------------------------+
#property copyright "Nexus - independent visual research implementation"
#property version "1.30"
#property strict
#property indicator_chart_window
#property indicator_buffers 3
#property indicator_plots   3
#property indicator_label1 "MA entry BUY"
#property indicator_type1 DRAW_ARROW
#property indicator_color1 clrLime
#property indicator_width1 1
#property indicator_label2 "MA entry SELL"
#property indicator_type2 DRAW_ARROW
#property indicator_color2 clrRed
#property indicator_width2 1
#property indicator_label3 "Moving average shifted (visual only)"
#property indicator_type3 DRAW_LINE
#property indicator_color3 clrDodgerBlue
#property indicator_width3 2

enum ENUM_NQ_EXIT_MODE
  {
   NQ_ORIGINAL_MA_REVERSAL=0, // v1.10: opposite crossover; no TP/SL execution
   NQ_VIRTUAL_TP_SL=1         // NEW strategy: simulated SL/TP execution
  };
input group "01 | SINAL DA MOVING AVERAGE 1.00"
input int                 InpMovingPeriod=12;
input int                 InpMovingShift=6;  // EA original: shift drawn on chart; buffer index 0
input ENUM_NQ_EXIT_MODE   InpExitMode=NQ_ORIGINAL_MA_REVERSAL;
input group "01b | VERSAO MELHORADA (testada M15 2020-2026)"
input bool                InpFiltroH4=true;      // Entrar so a favor da tendencia H4 (EMA50 x EMA200)
input double              InpCorpoMin=0.50;      // Vela do sinal forte: corpo minimo (0 = desligado)
input bool                InpSaidaValida=true;   // Sair so em sinal CONTRARIO VALIDO (com os filtros), nao em qualquer cruzamento
input int                 InpStopPts=1500;       // Stop de protecao em pontos no modo cruzamento (0 = sem stop)
input group "02 | HISTORICO E VISUAL (VWAP 1.22)"
input int                 InpHistoryBars=4500; // One window for entries, labels, stats
input bool                InpShowMA=true;  // MANTEM SOMENTE A MEDIA AZUL; TP/SL NO PAINEL
input bool                InpShowClosedPoints=true;  // result near entry: optional
input bool                InpShowExitMarkers=true;  // TP/SL/CROSS/TIME at exit
input bool                InpShowExitPoints=false;   // v1.12: desligado por padrao; usar so bolinha na saida
input double              InpExitLabelGapATR=0.65;
input bool                InpShowExitReasonStats=true;
input bool                InpShowPanel=true;
input double              InpArrowGapATR=0.50;
input group "03 | PLANO VIRTUAL OPCIONAL (NAO FAZ PARTE DO EA ORIGINAL)"
input int                 InpATRPeriod=14;
input double              InpStopATR=1.0;
input double              InpTargetR=1.5;
input int                 InpMaxHoldBars=500;   // Maximo de velas aberta (500 M15 ~ 5 dias; igual ao backtest). 0 = sem limite
input double              InpCostPoints=0.0;   // manually estimated, default GROSS
input double              InpLotForUSD=0.0;     // 0=no fictitious USD estimate
input group "04 | REFERENCIA DO EA ORIGINAL, NAO CALCULA SINAIS"
input double              InpMaximumRiskReference=0.02;
input double              InpDecreaseFactorReference=3.0;

double BuyBuf[],SellBuf[],MABuf[];
string g_prefix="";
datetime g_builtForBar=0;
// --- painel padrao Nexus
int g_e50=INVALID_HANDLE,g_e200=INVALID_HANDLE;
int g_G=0,g_R=0,g_F=0; double g_pts=0.,g_gp=0.,g_gl=0.;
int g_lastDir=0; datetime g_lastSigT=0;
int g_opDir=0; double g_opEn=0.,g_opSl=0.,g_opTp=0.;

struct SimPosition
  {
   bool active;
   int direction;
   int entryShift;
   double entry;
   double stop;
   double tp;
   double atr;
   int barsHeld;
  };

enum ENUM_NQ_CLOSE_REASON
  {
   NQ_CLOSE_REVERSE=0, // original opposite crossover (not TP/SL)
   NQ_CLOSE_TP=1,      // virtual take profit achieved
   NQ_CLOSE_SL=2,      // virtual protective stop achieved
   NQ_CLOSE_TIMEOUT=3  // optional holding limit
  };

void DeleteObjects()
  {
   for(int i=ObjectsTotal(0,-1,-1)-1;i>=0;i--)
     {
      string name=ObjectName(0,i,-1,-1);
      if(StringFind(name,g_prefix)==0) ObjectDelete(0,name);
     }
  }

void Hud(const string id,const int y,const string text,const color clr,const int size=9)
  {
   if(!InpShowPanel) return;
   string name=g_prefix+"HUD_"+id;
   if(!ObjectCreate(0,name,OBJ_LABEL,0,0,0)) return;
   ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_RIGHT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_ANCHOR,ANCHOR_RIGHT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,15);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,size);
   ObjectSetInteger(0,name,OBJPROP_COLOR,clr);
   ObjectSetString(0,name,OBJPROP_FONT,"Arial");
   ObjectSetString(0,name,OBJPROP_TEXT,text);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
  }

void PriceTag(const string id,const datetime when,const double price,
              const string txt,const color clr,const int anchor)
  {
   string name=g_prefix+"TAG_"+id;
   if(!ObjectCreate(0,name,OBJ_TEXT,0,when,price)) return;
   ObjectSetString(0,name,OBJPROP_TEXT,txt);
   ObjectSetInteger(0,name,OBJPROP_COLOR,clr);
   ObjectSetString(0,name,OBJPROP_FONT,"Segoe UI");
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,8);
   ObjectSetInteger(0,name,OBJPROP_ANCHOR,anchor);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
  }

// Draw one small EXIT DOT at the ACTUAL EXIT price.
// v1.12 keeps only a small green/red dot, with no text label on chart.
void ExitMark(const SimPosition &p,const int exitShift,const double exitPrice,
              const ENUM_NQ_CLOSE_REASON reason,const double points,
              const datetime &tm[],const double &lo[],const double &hi[])
  {
   if(!InpShowExitMarkers || exitShift<0) return;
   const string unique=IntegerToString((long)tm[p.entryShift])+"_"+
                       IntegerToString((long)tm[exitShift]);
   const color paint=(points>=0.0?clrLimeGreen:clrTomato);
   // Small simple dot at the virtual fill, no text label.
   string obj=g_prefix+"EXIT_DOT_"+unique;
   if(ObjectCreate(0,obj,OBJ_ARROW,0,tm[exitShift],exitPrice))
     {
      ObjectSetInteger(0,obj,OBJPROP_ARROWCODE,159);
      ObjectSetInteger(0,obj,OBJPROP_WIDTH,1);
      ObjectSetInteger(0,obj,OBJPROP_COLOR,paint);
      ObjectSetInteger(0,obj,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,obj,OBJPROP_HIDDEN,true);
     }
  }

// SMA value when the new bar OPENS, i.e. an opening tick plus 11
// preceding closes. Historical OHLC gives an approximation to the EA's
// iMA buffer at the first tick; bid/ask and exact feed ticks not present.
double MAAtOpen(const int j,const double &op[],const double &cl[],const int n)
  {
   if(j+InpMovingPeriod-1>=n) return EMPTY_VALUE;
   double s=op[j];
   for(int k=1;k<InpMovingPeriod;k++) s+=cl[j+k];
   return s/(double)InpMovingPeriod;
  }

//--- versao melhorada: sinal valido = cruzamento + H4 a favor + vela forte
int ClosedH4Shift(const datetime at)
  {
   int s=iBarShift(_Symbol,PERIOD_H4,at-1,false); if(s<0) return -1;
   if(iTime(_Symbol,PERIOD_H4,s)+PeriodSeconds(PERIOD_H4)>at) s++;
   return s;
  }
bool SinalValido(const int dir,const int sb,const datetime atOpen,const double &op[],const double &hi[],const double &lo[],const double &cl[])
  {
   if(InpCorpoMin>0)
     {
      double rg=hi[sb]-lo[sb]; if(rg<=0) return false;
      double body=(cl[sb]-op[sb])/rg;
      if(dir*body<InpCorpoMin) return false;
     }
   if(InpFiltroH4)
     {
      int s4=ClosedH4Shift(atOpen); if(s4<0) return false;
      double a[1],b[1];
      if(CopyBuffer(g_e50,0,s4,1,a)!=1 || CopyBuffer(g_e200,0,s4,1,b)!=1) return false;
      if(dir>0 && !(a[0]>b[0])) return false;
      if(dir<0 && !(a[0]<b[0])) return false;
     }
   return true;
  }

double MAAtClose(const int j,const double &cl[],const int n)
  {
   if(j+InpMovingPeriod-1>=n) return EMPTY_VALUE;
   double s=0.;
   for(int k=0;k<InpMovingPeriod;k++) s+=cl[j+k];
   return s/(double)InpMovingPeriod;
  }

void CloseVirtual(SimPosition &p,const int exitIndex,const double exitPrice,
                  const ENUM_NQ_CLOSE_REASON why,
                  const datetime &tm[],const double &lo[],const double &hi[],
                  int &green,int &red,int &flat,double &totalPts,
                  double &gains,double &losses,double &peak,double &dd,
                  int &tpCount,int &slCount,int &reverseCount,int &timeoutCount)
  {
   const double points=(p.direction*(exitPrice-p.entry)/_Point)-InpCostPoints;
   totalPts+=points;
   if(points>0.00000001) { green++; gains+=points; }
   else if(points< -0.00000001) { red++; losses+=-points; }
   else flat++;
   if(totalPts>peak) peak=totalPts;
   dd=MathMax(dd,peak-totalPts);
   if(why==NQ_CLOSE_TP) tpCount++;
   else if(why==NQ_CLOSE_SL) slCount++;
   else if(why==NQ_CLOSE_TIMEOUT) timeoutCount++;
   else reverseCount++;
   ExitMark(p,exitIndex,exitPrice,why,points,tm,lo,hi);
   {  // padrao Nexus: trajeto pontilhado entrada -> saida + ponto na entrada
      const color pc=(points>=0.0?clrLime:clrRed);
      const string key=IntegerToString((long)tm[p.entryShift]);
      const string tip=(p.direction>0?"COMPRA ":"VENDA ")+DoubleToString(p.entry,_Digits)+" -> "+DoubleToString(exitPrice,_Digits)+
                       "  ["+(why==NQ_CLOSE_TP?"TP":(why==NQ_CLOSE_SL?"SL":(why==NQ_CLOSE_TIMEOUT?"TEMPO":"CRUZAMENTO")))+"]";
      string ln=g_prefix+"PATH_"+key;
      if(ObjectCreate(0,ln,OBJ_TREND,0,tm[p.entryShift],p.entry,tm[exitIndex],exitPrice))
        {
         ObjectSetInteger(0,ln,OBJPROP_COLOR,pc); ObjectSetInteger(0,ln,OBJPROP_STYLE,STYLE_DOT);
         ObjectSetInteger(0,ln,OBJPROP_RAY_RIGHT,false); ObjectSetInteger(0,ln,OBJPROP_BACK,true);
         ObjectSetInteger(0,ln,OBJPROP_SELECTABLE,false); ObjectSetInteger(0,ln,OBJPROP_HIDDEN,true);
         ObjectSetString(0,ln,OBJPROP_TOOLTIP,tip);
        }
      string dn=g_prefix+"PIN_"+key;
      if(ObjectCreate(0,dn,OBJ_ARROW,0,tm[p.entryShift],p.entry))
        {
         ObjectSetInteger(0,dn,OBJPROP_ARROWCODE,159); ObjectSetInteger(0,dn,OBJPROP_COLOR,clrSilver);
         ObjectSetInteger(0,dn,OBJPROP_ANCHOR,ANCHOR_CENTER);
         ObjectSetInteger(0,dn,OBJPROP_SELECTABLE,false); ObjectSetInteger(0,dn,OBJPROP_HIDDEN,true);
         ObjectSetString(0,dn,OBJPROP_TOOLTIP,tip);
        }
      ObjectSetString(0,g_prefix+"EXIT_DOT_"+key+"_"+IntegerToString((long)tm[exitIndex]),OBJPROP_TOOLTIP,tip);
   }
   if(InpShowClosedPoints)
     {
      string txt=(points>0.5?"+":"")+DoubleToString(points,0)+" pts";
      const double price=(p.direction>0 ? lo[p.entryShift]-0.9*p.atr :
                             hi[p.entryShift]+0.9*p.atr);
      PriceTag(IntegerToString((long)tm[p.entryShift]),tm[p.entryShift],price,txt,
               points>=0?clrLime:clrRed,ANCHOR_CENTER);
     }
   p.active=false;
  }

int OnInit()
  {
   if(InpMovingPeriod<2 || InpMovingPeriod>500 || InpMovingShift<0 ||
      InpMovingShift>100 || InpHistoryBars<100 || InpATRPeriod<2 ||
      InpStopATR<=0 || InpTargetR<=0 || InpCostPoints<0 ||
      InpArrowGapATR<0 || InpLotForUSD<0 || InpMaxHoldBars<0 ||
      InpExitLabelGapATR<0 || InpExitLabelGapATR>10)
      return INIT_PARAMETERS_INCORRECT;
   SetIndexBuffer(0,BuyBuf,INDICATOR_DATA);
   SetIndexBuffer(1,SellBuf,INDICATOR_DATA);
   SetIndexBuffer(2,MABuf,INDICATOR_DATA);
   ArraySetAsSeries(BuyBuf,true);
   ArraySetAsSeries(SellBuf,true);
   ArraySetAsSeries(MABuf,true);
   PlotIndexSetInteger(0,PLOT_ARROW,233);
   PlotIndexSetInteger(1,PLOT_ARROW,234);
   PlotIndexSetInteger(0,PLOT_ARROW_SHIFT,14);
   PlotIndexSetInteger(1,PLOT_ARROW_SHIFT,-14);
   PlotIndexSetInteger(2,PLOT_SHIFT,InpMovingShift);
   PlotIndexSetDouble(0,PLOT_EMPTY_VALUE,EMPTY_VALUE);
   PlotIndexSetDouble(1,PLOT_EMPTY_VALUE,EMPTY_VALUE);
   PlotIndexSetDouble(2,PLOT_EMPTY_VALUE,EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME,
                      "NEXUS MA12/6 PLUS v1.30");
   g_prefix="NQMA111_"+IntegerToString((long)ChartID())+"_"+
               IntegerToString((long)GetTickCount())+"_";
   g_builtForBar=0;
   g_e50=iMA(_Symbol,PERIOD_H4,50,0,MODE_EMA,PRICE_CLOSE);
   g_e200=iMA(_Symbol,PERIOD_H4,200,0,MODE_EMA,PRICE_CLOSE);
   EventSetTimer(1);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   if(g_e50!=INVALID_HANDLE) IndicatorRelease(g_e50);
   if(g_e200!=INVALID_HANDLE) IndicatorRelease(g_e200);
   DeleteObjects();
  }

// --- Painel padrao Nexus (estilo NQ HULL21): lado direito, fundo escuro, rotulo | valor
void PLabel(const string key,int x,int y,const string txt,color c,int size=9,const string font="Segoe UI",ENUM_ANCHOR_POINT anc=ANCHOR_LEFT_UPPER)
  {
   string n=g_prefix+"P_"+key;
   if(ObjectFind(0,n)<0)
     {
      ObjectCreate(0,n,OBJ_LABEL,0,0,0);
      ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_UPPER);
      ObjectSetInteger(0,n,OBJPROP_HIDDEN,true); ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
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
string SgnI(double v){ long r=(long)MathRound(v); return (r>0?"+":"")+IntegerToString(r); }
void DrawPanel()
  {
   if(!InpShowPanel) return;
   const int W=250,RH=19,Y=24;
   int cw=(int)ChartGetInteger(0,CHART_WIDTH_IN_PIXELS);
   const int X=MathMax(0,cw-W-12),LX=X+12,VX=X+112;
   const color BG=C'22,24,30',LINE=C'55,60,70',LBL=C'150,155,165',TXT=clrWhite;
   PBox("BG",X,Y,W,12+RH*11,BG,LINE);
   PLabel("T1",LX,Y+8,"NEXUS MA 12/6 PLUS",TXT,10,"Segoe UI Semibold");
   PLabel("T2",X+W-10,Y+11,_Symbol+"  "+StringSubstr(EnumToString(_Period),7),LBL,8,"Segoe UI",ANCHOR_RIGHT_UPPER);
   PBox("SEP0",X+8,Y+8+RH+6,W-16,1,LINE,LINE);
   int y=Y+12+RH+4;
   double a[1],b[1]; string tt="—"; color tc=LBL;
   if(CopyBuffer(g_e50,0,1,1,a)==1 && CopyBuffer(g_e200,0,1,1,b)==1 && b[0]>0)
     { if(MathAbs(a[0]-b[0])/b[0]<0.002){tt="LATERAL";tc=clrGold;} else if(a[0]>b[0]){tt="ALTA";tc=clrLime;} else {tt="BAIXA";tc=clrRed;} }
   PLabel("L1",LX,y,"Tendência",LBL); PLabel("V1",VX,y,tt,tc); y+=RH;
   string sg="—"; color sc=LBL;
   if(g_lastDir!=0){ sg=(g_lastDir>0?"COMPRA  ":"VENDA  ")+(TimeCurrent()-g_lastSigT>86400?TimeToString(g_lastSigT,TIME_DATE|TIME_MINUTES):TimeToString(g_lastSigT,TIME_MINUTES)); sc=(g_lastDir>0?clrLime:clrRed); }
   PLabel("L2",LX,y,"Sinal",LBL); PLabel("V2",VX,y,sg,sc); y+=RH;
   bool op=(g_opDir!=0), virt=(InpExitMode==NQ_VIRTUAL_TP_SL);
   PLabel("L3",LX,y,"Entrada",LBL); PLabel("V3",VX,y,op?DoubleToString(g_opEn,_Digits):"—",TXT); y+=RH;
   PLabel("L4",LX,y,"Stop",LBL);    PLabel("V4",VX,y,op?((virt||InpStopPts>0)?DoubleToString(g_opSl,_Digits):"cruzamento"):"—",clrRed); y+=RH;
   PLabel("L5",LX,y,"Alvo",LBL);    PLabel("V5",VX,y,op?(virt?DoubleToString(g_opTp,_Digits):"cruzamento"):"—",clrLime); y+=RH;
   string ag="sem posição"; color ac=LBL;
   if(op){ double px=(g_opDir>0?SymbolInfoDouble(_Symbol,SYMBOL_BID):SymbolInfoDouble(_Symbol,SYMBOL_ASK));
           double v=g_opDir*(px-g_opEn)/_Point; ag=SgnI(v)+" pts"; ac=(v>=0?clrLime:clrRed); }
   PLabel("L6",LX,y,"Agora",LBL); PLabel("V6",VX,y,ag,ac); y+=RH;
   PBox("SEP1",X+8,y+2,W-16,1,LINE,LINE); y+=8;
   PLabel("L7",LX,y,"Pontos",LBL); PLabel("V7",VX,y,SgnI(g_pts)+" pts",(g_pts>=0?clrLime:clrRed)); y+=RH;
   int tot=g_G+g_R+g_F;
   string pf=(g_gl>0?DoubleToString(g_gp/g_gl,2):"—")+"  |  "+(tot>0?IntegerToString((int)MathRound(100.0*g_G/tot))+"%":"—");
   PLabel("L8",LX,y,"PF / acerto",LBL); PLabel("V8",VX,y,pf,TXT); y+=RH;
   int rem=(int)(iTime(_Symbol,_Period,0)+PeriodSeconds()-TimeCurrent()); if(rem<0)rem=0;
   string cd=(rem>=3600?StringFormat("%d:%02d:%02d",rem/3600,(rem%3600)/60,rem%60):StringFormat("%02d:%02d",rem/60,rem%60));
   PLabel("L9",LX,y,"Candle fecha",LBL); PLabel("V9",VX,y,cd,TXT);
  }
void OnTimer(){ DrawPanel(); ChartRedraw(0); }
void OnChartEvent(const int id,const long &lp,const double &dp,const string &sp){ if(id==CHARTEVENT_CHART_CHANGE){ DrawPanel(); ChartRedraw(0); } }

int OnCalculate(const int rates_total,const int prev_calculated,
                const datetime &time[],const double &open[],
                const double &high[],const double &low[],
                const double &close[],const long &tick_volume[],
                const long &volume[],const int &spread[])
  {
   if(rates_total<InpMovingPeriod+100) return 0;
   // H4 EMA50/200 precisam estar calculadas; senao o filtro recusa tudo e nao aparece nenhuma seta
   if(InpFiltroH4 && (BarsCalculated(g_e50)<210 || BarsCalculated(g_e200)<210)) { g_builtForBar=0; return 0; }
   ArraySetAsSeries(time,true);ArraySetAsSeries(open,true);
   ArraySetAsSeries(high,true);ArraySetAsSeries(low,true);
   ArraySetAsSeries(close,true);
   if(prev_calculated==rates_total && g_builtForBar==time[0]) return rates_total;
   g_builtForBar=time[0];
   DeleteObjects();
   ArrayInitialize(BuyBuf,EMPTY_VALUE);
   ArrayInitialize(SellBuf,EMPTY_VALUE);
   ArrayInitialize(MABuf,EMPTY_VALUE);

   int oldest=MathMin(InpHistoryBars-1,rates_total-InpMovingPeriod-2);
   if(oldest<100) return rates_total;
   double atr[];ArrayResize(atr,rates_total);ArraySetAsSeries(atr,true);
   int seed=MathMin(rates_total-2,oldest+InpMovingPeriod+InpATRPeriod+8);
   for(int i=seed;i>=0;i--)
     {
      const double prevCl=close[i+1];
      double tr=MathMax(high[i]-low[i],
                     MathMax(MathAbs(high[i]-prevCl),MathAbs(low[i]-prevCl)));
      atr[i]=(i==seed ? tr : (atr[i+1]*(InpATRPeriod-1)+tr)/InpATRPeriod);
     }
   if(InpShowMA)
      for(int i=oldest;i>=0;i--)
         MABuf[i]=MAAtClose(i,close,rates_total);

   g_lastDir=0; g_lastSigT=0;
   SimPosition p;
   p.active=false;p.direction=0;p.entryShift=-1;p.entry=0.;
   p.stop=0.;p.tp=0.;p.atr=0.;p.barsHeld=0;
   int green=0,red=0,flat=0;
   double totalPts=0.,gains=0.,losses=0.,peak=0.,maxDD=0.;
   int tpCount=0,slCount=0,reverseCount=0,timeoutCount=0;

   // Walk oldest -> newest. At bar j OPEN, bar j+1 just closed.
   // Current still-open bar 0 may initiate a virtual entry, but its future
   // close/high/low are never evaluated here.
   for(int j=oldest;j>=0;j--)
     {
      const double moving=MAAtOpen(j,open,close,rates_total);
      if(moving==EMPTY_VALUE) continue;
      const int signalBar=j+1;
      const bool buyCross=(open[signalBar]<moving && close[signalBar]>moving);
      const bool sellCross=(open[signalBar]>moving && close[signalBar]<moving);
      if(p.active)
        {
         bool shouldClose=false;
         double exitPrice=0.;
         int closingShift=j;
         ENUM_NQ_CLOSE_REASON closeWhy=NQ_CLOSE_REVERSE;
         if(InpExitMode==NQ_ORIGINAL_MA_REVERSAL)
           {
            // stop de protecao (vela fechada, stop primeiro)
            if(InpStopPts>0 && signalBar<=p.entryShift &&
               (p.direction>0 ? low[signalBar]<=p.stop : high[signalBar]>=p.stop))
              {
               exitPrice=(p.direction>0 ? MathMin(open[signalBar],p.stop) : MathMax(open[signalBar],p.stop));
               closingShift=signalBar; closeWhy=NQ_CLOSE_SL; shouldClose=true;
              }
            else
              {
               // saida no cruzamento contrario; na versao melhorada, so se o sinal contrario for valido
               shouldClose=(p.direction>0 ? sellCross:buyCross);
               if(shouldClose && InpSaidaValida && !SinalValido(-p.direction,signalBar,time[j],open,high,low,close)) shouldClose=false;
               if(shouldClose) exitPrice=open[j];
               // limite de tempo (igual ao backtest): fecha na abertura da vela atual
               if(!shouldClose && InpMaxHoldBars>0 && p.barsHeld>=InpMaxHoldBars)
                 { exitPrice=open[j]; closeWhy=NQ_CLOSE_TIMEOUT; shouldClose=true; }
              }
           }
         else if(signalBar<=p.entryShift)
           {
            // Completed candle since entry, use stop-first (conservative)
            const bool hitStop=(p.direction>0 ? low[signalBar]<=p.stop:
                                                    high[signalBar]>=p.stop);
            const bool hitTP=(p.direction>0 ? high[signalBar]>=p.tp:
                                                  low[signalBar]<=p.tp);
            if(hitStop)
              {
               exitPrice=(p.direction>0 ? MathMin(open[signalBar],p.stop):
                                             MathMax(open[signalBar],p.stop));
               closingShift=signalBar;closeWhy=NQ_CLOSE_SL;
               shouldClose=true;
              }
            else if(hitTP)
              {
               exitPrice=p.tp;closingShift=signalBar;
               closeWhy=NQ_CLOSE_TP;shouldClose=true;
              }
            else if(InpMaxHoldBars>0 && p.barsHeld>=InpMaxHoldBars)
              {
               exitPrice=close[signalBar];closingShift=signalBar;
               closeWhy=NQ_CLOSE_TIMEOUT;shouldClose=true;
              }
           }
         if(shouldClose)
           {
            CloseVirtual(p,closingShift,exitPrice,closeWhy,time,low,high,
                         green,red,flat,totalPts,gains,losses,peak,maxDD,
                         tpCount,slCount,reverseCount,timeoutCount);
            continue; // v1.10 has no immediate reentry on the same first tick.
           }
         p.barsHeld++;
         continue;
        }
      if(j==oldest) continue;
      if(buyCross==sellCross) continue;
      const int dir=(buyCross?1:-1);
      if(!SinalValido(dir,signalBar,time[j],open,high,low,close)) continue;   // versao melhorada
      const double px=open[j];
      const double a=MathMax(atr[signalBar],_Point*5.0);
      p.active=true;p.direction=dir;p.entryShift=j;
      p.entry=px;p.atr=a;p.barsHeld=0;
      p.stop=NormalizeDouble(px-dir*InpStopATR*a,_Digits);
      if(InpExitMode==NQ_ORIGINAL_MA_REVERSAL && InpStopPts>0) p.stop=NormalizeDouble(px-dir*InpStopPts*_Point,_Digits);
      p.tp=NormalizeDouble(px+dir*InpTargetR*InpStopATR*a,_Digits);
      if(dir>0) BuyBuf[j]=low[j];      // padrao Nexus: seta pequena colada no candle
      else SellBuf[j]=high[j];
      g_lastDir=dir; g_lastSigT=time[j];
     }

   g_G=green; g_R=red; g_F=flat; g_pts=totalPts; g_gp=gains; g_gl=losses;
   g_opDir=(p.active?p.direction:0); g_opEn=p.entry; g_opSl=p.stop; g_opTp=p.tp;
   if(p.active && p.entryShift>=0)
     {  // operacao aberta: linhas COMPRA/VENDA, SL e ALVO com pontos + "aberto"
      const datetime t0=time[p.entryShift], t1=time[0]+PeriodSeconds()*6;
      const bool virt=(InpExitMode==NQ_VIRTUAL_TP_SL);
      string ln[3]={"OPEN_E","OPEN_S","OPEN_T"}; double lv[3]; lv[0]=p.entry; lv[1]=p.stop; lv[2]=p.tp;
      color lc[3]={clrSilver,clrRed,clrLime};
      const int nl=(virt?3:(InpStopPts>0?2:1));
      for(int k=0;k<nl;k++)
        {
         string nm=g_prefix+ln[k];
         if(ObjectCreate(0,nm,OBJ_TREND,0,t0,lv[k],t1,lv[k]))
           { ObjectSetInteger(0,nm,OBJPROP_COLOR,lc[k]); ObjectSetInteger(0,nm,OBJPROP_STYLE,(k==0?STYLE_DOT:STYLE_SOLID));
             ObjectSetInteger(0,nm,OBJPROP_RAY_RIGHT,false); ObjectSetInteger(0,nm,OBJPROP_SELECTABLE,false); ObjectSetInteger(0,nm,OBJPROP_HIDDEN,true); }
        }
      PriceTag("OPEN_ET",t0,p.entry,(p.direction>0?"COMPRA ":"VENDA ")+DoubleToString(p.entry,_Digits),clrSilver,ANCHOR_LEFT_LOWER);
      if(virt || InpStopPts>0)
         PriceTag("OPEN_ST",t1,p.stop,"SL "+DoubleToString(p.stop,_Digits)+"  "+SgnI(p.direction*(p.stop-p.entry)/_Point),clrRed,ANCHOR_LEFT);
      if(virt)
        {
         PriceTag("OPEN_TT",t1,p.tp,"ALVO "+DoubleToString(p.tp,_Digits)+"  "+SgnI(p.direction*(p.tp-p.entry)/_Point),clrLime,ANCHOR_LEFT);
        }
      PriceTag("OPEN_AB",t0,(p.direction>0?low[p.entryShift]-0.9*p.atr:high[p.entryShift]+0.9*p.atr),"aberto",clrSilver,ANCHOR_CENTER);
     }
   DrawPanel();
   return rates_total;
  }
//+------------------------------------------------------------------+
