//+------------------------------------------------------------------+
//| NEXUS MOVING AVERAGE 12/6 - v1.12 bolinha de saida simples       |
//| Base: sinais da v1.10 preservados; sem paridade oficial MT5  |
//| Research-only. No orders. TP/SL optional virtual simulation.     |
//+------------------------------------------------------------------+
#property copyright "Nexus - independent visual research implementation"
#property version "1.12"
#property strict
#property indicator_chart_window
#property indicator_buffers 3
#property indicator_plots   3
#property indicator_label1 "MA entry BUY"
#property indicator_type1 DRAW_ARROW
#property indicator_color1 clrLimeGreen
#property indicator_width1 1
#property indicator_label2 "MA entry SELL"
#property indicator_type2 DRAW_ARROW
#property indicator_color2 clrTomato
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
input int                 InpMaxHoldBars=0;     // 0 = no timeout
input double              InpCostPoints=0.0;   // manually estimated, default GROSS
input double              InpLotForUSD=0.0;     // 0=no fictitious USD estimate
input group "04 | REFERENCIA DO EA ORIGINAL, NAO CALCULA SINAIS"
input double              InpMaximumRiskReference=0.02;
input double              InpDecreaseFactorReference=3.0;

double BuyBuf[],SellBuf[],MABuf[];
string g_prefix="";
datetime g_builtForBar=0;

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
   if(InpShowClosedPoints)
     {
      string txt=(points>=0?"+":"")+DoubleToString(points,0)+" pts";
      const double price=(p.direction>0 ? lo[p.entryShift]-1.10*p.atr :
                             hi[p.entryShift]+1.10*p.atr);
      PriceTag(IntegerToString((long)tm[p.entryShift]),tm[p.entryShift],price,txt,
               points>=0?clrLimeGreen:clrTomato,
               p.direction>0?ANCHOR_UPPER:ANCHOR_LOWER);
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
   PlotIndexSetInteger(2,PLOT_SHIFT,InpMovingShift);
   PlotIndexSetDouble(0,PLOT_EMPTY_VALUE,EMPTY_VALUE);
   PlotIndexSetDouble(1,PLOT_EMPTY_VALUE,EMPTY_VALUE);
   PlotIndexSetDouble(2,PLOT_EMPTY_VALUE,EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME,
                      "NEXUS MA12/6 v1.12 | BOLINHA NA SAIDA | sem linhas");
   g_prefix="NQMA111_"+IntegerToString((long)ChartID())+"_"+
               IntegerToString((long)GetTickCount())+"_";
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason) { DeleteObjects(); }

int OnCalculate(const int rates_total,const int prev_calculated,
                const datetime &time[],const double &open[],
                const double &high[],const double &low[],
                const double &close[],const long &tick_volume[],
                const long &volume[],const int &spread[])
  {
   if(rates_total<InpMovingPeriod+100) return 0;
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
            // v1.10 simulated exit: first tick of next bar, opposite crossover.
            shouldClose=(p.direction>0 ? sellCross:buyCross);
            if(shouldClose) exitPrice=open[j];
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
      const double px=open[j];
      const double a=MathMax(atr[signalBar],_Point*5.0);
      p.active=true;p.direction=dir;p.entryShift=j;
      p.entry=px;p.atr=a;p.barsHeld=0;
      p.stop=NormalizeDouble(px-dir*InpStopATR*a,_Digits);
      p.tp=NormalizeDouble(px+dir*InpTargetR*InpStopATR*a,_Digits);
      if(dir>0) BuyBuf[j]=low[j]-a*InpArrowGapATR;
      else SellBuf[j]=high[j]+a*InpArrowGapATR;
     }

   const int n=green+red+flat;
   const double hit=(n>0?100.0*green/n:0.0);
   const string pf=(losses>0?DoubleToString(gains/losses,2):"n/d");
   Hud("TITLE",17,"NEXUS MOVING AVERAGE 12/6 | RESULTADOS",clrWhite,9);
   Hud("G",39,"GREEN: "+IntegerToString(green),clrLimeGreen,9);
   Hud("R",58,"RED: "+IntegerToString(red),clrTomato,9);
   Hud("TOTAL",79,"TOTAL: "+(totalPts>=0?"+":"")+
                    DoubleToString(totalPts,0)+" pts",
                    totalPts>=0?clrLimeGreen:clrTomato,10);
   Hud("COUNT",99,"Fechadas: "+IntegerToString(n)+
                       " | Aberta: "+(p.active?"1":"0"),clrWhite,8);
   Hud("STATS",119,"Acerto: "+DoubleToString(hit,1)+"% | PF: "+pf+
                       " | DD: "+DoubleToString(maxDD,0)+" pts",clrSilver,8);
   if(InpLotForUSD>0)
     {
      const double tickVal=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE);
      const double tickSize=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
      if(tickVal>0 && tickSize>0)
        {
         const double estUsd=totalPts*_Point/tickSize*tickVal*InpLotForUSD;
         Hud("USD",137,"LUCRO EST. (USD): "+DoubleToString(estUsd,2),
              estUsd>=0?clrLimeGreen:clrTomato,9);
        }
      else Hud("USD",137,"USD estimado indisponivel para simbolo",clrSilver,8);
     }
   else Hud("USD",137,"LUCRO EM USD: informe lote simulado (0 = oculto)",clrSilver,7);
   const string mode=(InpExitMode==NQ_ORIGINAL_MA_REVERSAL ?
                     "SAIDA: CRUZAMENTO MA ORIGINAL" : "SAIDA: TP/SL VIRTUAL");
   Hud("MODE",156,mode,clrSilver,8);
   if(InpShowExitReasonStats)
      Hud("REASONS",174,"Saidas: TP="+IntegerToString(tpCount)+
          " | SL="+IntegerToString(slCount)+
          " | Cruz="+IntegerToString(reverseCount)+
          " | Tempo="+IntegerToString(timeoutCount),clrSilver,8);
   Hud("NOTE",193,"Simulado bruto | ultimos "+IntegerToString(oldest+1)+
                   " candles | shift visual="+IntegerToString(InpMovingShift),clrSilver,7);
   if(p.active)
     {
      Hud("PLAN",212,(p.direction>0?"COMPRA":"VENDA")+
          " | ENTRADA: "+DoubleToString(p.entry,_Digits)+
          "  SL: "+DoubleToString(p.stop,_Digits),clrWhite,8);
      Hud("PTP",230,"TP: "+DoubleToString(p.tp,_Digits)+
          (InpExitMode==NQ_ORIGINAL_MA_REVERSAL ? " (referencia)":" (executa sim.)"),
          clrLimeGreen,8);
     }
   Hud("RISK",249,"NAO opera | custos hipoteticos | nao replica US$ do EA",clrSilver,7);
   return rates_total;
  }
//+------------------------------------------------------------------+
