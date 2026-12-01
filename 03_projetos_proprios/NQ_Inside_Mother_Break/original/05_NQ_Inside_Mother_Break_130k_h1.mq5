// NEXUS QUANT - INDICADOR CUSTOMIZADO MT5 (SEM TRADING)
// Sinais fechados da pesquisa: seta no candle SEGUINTE ao sinal.
// REGRA: nenhum trade, ordem, ordem pendente ou alteracao de posicao.
// MQL5 port experimental: compilar/testar no MetaEditor antes de usar.
#define STRATEGY_ID 4
#define STRATEGY_TF _Period
#define STRATEGY_LABEL "Inside Mother Break M12 (historico)"
#property copyright "Nexus Quant Research"
#property version "6.00"
#property strict
#property description "Indicador de sinais; NAO E ROBÔ/EXPERT ADVISOR. Zero ordens. Regras historicas ainda requerem validacao."
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots 2
#property indicator_label1 "Compra"
#property indicator_type1 DRAW_ARROW
#property indicator_color1 clrLimeGreen
#property indicator_width1 2
#property indicator_label2 "Venda"
#property indicator_type2 DRAW_ARROW
#property indicator_color2 clrTomato
#property indicator_width2 2

#define WARM_BARS 240

input group "01 - Visualizacao"
input int InpHistoryBars = 4500;     // CANDLES FECHADOS com setas, resultados e estatisticas
input double InpArrowOffsetATR = 0.65; // Deslocamento vertical de seta em ATR
input bool InpShowAlerts = false;     // Alertas somente em novo candle
input bool InpPushAlerts = false;     // Push MT5 opcional (configurar terminal)
input bool InpShowStatistics = true;    // Painel GREEN, RED, TOTAL como VWAP 1.22
input bool InpShowOutcomeText = true;  // +pts verde / -pts vermelho abaixo da seta
input bool InpShowExitMark = true;     // TP/SL/TIME na barra do encerramento
input bool InpShowEntrySLTP = true;   // Linhas somente enquanto posicao virtual ativa
input double InpTargetR = 1.50;      // Mesmo TP unico do VWAP 1.22 (visualizacao)
input int InpMaxHoldingBars = 48;    // Mesmo timeout do VWAP 1.22
input int InpMinBarsBetweenEntries = 1; // Evita entrada no candle do encerramento
input double InpSimulatedLots = 0.0; // 0: nao informar $$; >0: resultado BRUTO estimado
input group "02 - Estrutura do preco (atualiza em candle FECHADO)"
input bool InpShowStructure = true;            // SUP/RES + linhas de tendencia dinamicas
input bool InpShowSupportResistance = true;    // Suporte/resistencia confirmados
input bool InpShowLTA = true;                  // Linha de tendencia de alta (2 fundos)
input bool InpShowLTB = true;                  // Linha de tendencia de baixa (2 topos)
input bool InpShowStructureLabels = true;
input int InpStructureLookbackBars = 350;      // Janela de busca por pivots
input int InpSwingLeft = 5;                    // Velas FECHADAS a esquerda
input int InpSwingRight = 4;                   // Velas FECHADAS a direita, evita look-ahead
input int InpStructureLineWidth = 2;
input group "03 - Configuracao da estrategia original"
input double InpCostPerOunceAssumed = 1.20; // Relevante SOMENTE na variante 10
input int InpServerUtcOffsetHours = 0; // Servidor - UTC; corrigir DST manualmente

double NqBuyArrows[];
double NqSellArrows[];
MqlRates nqRates[];
int nqN=0;
double nqAtr[],nqEma21[],nqEma55[],nqRvol[],nqVwap[];
double nqRsi14[],nqMacdHist[];
datetime nqLastCalculatedBar=0;
datetime nqLastAlertedSignal=0;

// UTC conversion used by session models and the shared VWAP accumulator.
int NQ_UtcDay(datetime brokerTime)
  {
   datetime t=brokerTime-InpServerUtcOffsetHours*3600;
   MqlDateTime tm; TimeToStruct(t,tm);
   return tm.year*10000+tm.mon*100+tm.day;
  }
int NQ_UtcHour(datetime brokerTime)
  {
   datetime t=brokerTime-InpServerUtcOffsetHours*3600;
   MqlDateTime tm; TimeToStruct(t,tm);
   return tm.hour;
  }

double NQ_Abs(const double x){return MathAbs(x);}
double NQ_Min(const double a,const double b){return MathMin(a,b);}
double NQ_Max(const double a,const double b){return MathMax(a,b);}
double NQ_Clamp(const double x){return MathMax(0.,MathMin(1.,x));}
double NQ_Body(const int i)
  {
   if(i<0 || i>=nqN) return 0.;
   return (nqRates[i].close-nqRates[i].open)/MathMax(1e-8,nqRates[i].high-nqRates[i].low);
  }
double NQ_EMA_Step(const double last,const double next,const double alpha)
  { return alpha*next+(1.-alpha)*last; }
double NQ_RollHigh(const int last,const int len)
  {
   if(last-len+1<0) return EMPTY_VALUE;
   double m=-DBL_MAX;
   for(int j=last-len+1;j<=last;j++)m=MathMax(m,nqRates[j].high);
   return m;
  }
double NQ_RollLow(const int last,const int len)
  {
   if(last-len+1<0) return EMPTY_VALUE;
   double m=DBL_MAX;
   for(int j=last-len+1;j<=last;j++)m=MathMin(m,nqRates[j].low);
   return m;
  }
double NQ_TrueRange(const int i)
  {
   double prev=(i>0?nqRates[i-1].close:nqRates[i].close);
   return MathMax(nqRates[i].high-nqRates[i].low,
    MathMax(MathAbs(nqRates[i].high-prev),MathAbs(nqRates[i].low-prev)));
  }
double NQ_WmaClose(const int i,const int len)
  {
   if(i<len-1)return EMPTY_VALUE;
   double total=0.,weights=0.;
   for(int k=0;k<len;k++)
     {double w=(double)(len-k);total+=nqRates[i-k].close*w;weights+=w;}
   return total/weights;
  }
double NQ_HMA21(const int i)
  {
   // Python: WMA5(2*WMA10(close)-WMA21(close)), not generic HMA.
   if(i<24)return EMPTY_VALUE;
   double total=0.;
   for(int k=0;k<5;k++)
     {double v=2.*NQ_WmaClose(i-k,10)-NQ_WmaClose(i-k,21);
      total+=(5.-k)*v;}
   return total/15.;
  }
double NQ_InitialRisk(const int signalBar,const int side,const double stop)
  {
   if(signalBar+1>=nqN) return -1.;
   return (double)side*(nqRates[signalBar+1].open-stop);
  }

bool NQ_LoadIndicators(const int availableBars)
  {
   ArraySetAsSeries(nqRates,false);
   // History window is an EXACT display cap. Additional warmup is loaded
   // exclusively to calculate stable signals and never counted as results.
   // No hidden 350-bar or 60000-bar limit; terminal availability governs.
   const double need=MathMax((double)InpHistoryBars,
        (double)(InpStructureLookbackBars+InpSwingLeft+InpSwingRight+10));
   const int request=(int)MathMin((double)availableBars,
        need+WARM_BARS+InpMaxHoldingBars+12.);
   nqN=CopyRates(_Symbol,STRATEGY_TF,0,request,nqRates);
   if(nqN<WARM_BARS+5) return false;
   ArraySetAsSeries(nqRates,false);
   ArrayResize(nqAtr,nqN);ArrayResize(nqEma21,nqN);
   ArrayResize(nqEma55,nqN);ArrayResize(nqRvol,nqN);
   ArrayResize(nqVwap,nqN);ArrayResize(nqRsi14,nqN);
   ArrayResize(nqMacdHist,nqN);
   double macdFast=0.,macdSlow=0.,macdSignal=0.;
   double upAvg=0., downAvg=0.;
   double volumeAccum=0.,pxVolumeAccum=0.;
   int currentDay=0;
   for(int i=0;i<nqN;i++)
     {
      double close=nqRates[i].close;
      double delta=i>0?close-nqRates[i-1].close:0.;
      double tr=NQ_TrueRange(i);
      if(i==0)
        {
         nqAtr[i]=tr;nqEma21[i]=close;nqEma55[i]=close;
         macdFast=close;macdSlow=close;macdSignal=0.;
        }
      else
        {
         nqAtr[i]=NQ_EMA_Step(nqAtr[i-1],tr,1./14.);
         nqEma21[i]=NQ_EMA_Step(nqEma21[i-1],close,2./22.);
         nqEma55[i]=NQ_EMA_Step(nqEma55[i-1],close,2./56.);
         macdFast=NQ_EMA_Step(macdFast,close,2./13.);
         macdSlow=NQ_EMA_Step(macdSlow,close,2./27.);
         upAvg=NQ_EMA_Step(upAvg,MathMax(0.,delta),1./14.);
         downAvg=NQ_EMA_Step(downAvg,MathMax(0.,-delta),1./14.);
        }
      double macd=macdFast-macdSlow;
      macdSignal=(i==0?macd:NQ_EMA_Step(macdSignal,macd,2./10.));
      nqMacdHist[i]=macd-macdSignal;
      nqRsi14[i]=(downAvg<=0.?(upAvg<=0.?50.:100.):(upAvg<=0.?0.:(100.-100./(1.+upAvg/downAvg))));
      double avg=0.;
      if(i>=20)
        {
         for(int j=i-20;j<i;j++)avg+=(double)nqRates[j].tick_volume;
         avg/=20.;
        }
      nqRvol[i]=(avg>0.?(double)nqRates[i].tick_volume/avg:0.);
      int day=NQ_UtcDay(nqRates[i].time);
      if(day!=currentDay)
        {currentDay=day;volumeAccum=0.;pxVolumeAccum=0.;}
      double vol=(double)nqRates[i].tick_volume;
      double typical=(nqRates[i].high+nqRates[i].low+close)/3.;
      pxVolumeAccum+=typical*vol;volumeAccum+=vol;
      nqVwap[i]=(volumeAccum>0.?pxVolumeAccum/volumeAccum:close);
     }
   return true;
  }

// For session flags, never use high/low of a later UTC bar.
bool NQ_AsiaRange(const int i,const int endUTC,const bool requireFull,
                  double &high,double &low)
  {
   high=-DBL_MAX;low=DBL_MAX;int count=0;
   int day=NQ_UtcDay(nqRates[i].time);
   for(int j=i;j>=0;j--)
     {
      if(NQ_UtcDay(nqRates[j].time)!=day)break;
      int h=NQ_UtcHour(nqRates[j].time);
      if(h>=0 && h<endUTC)
        {high=MathMax(high,nqRates[j].high);
         low=MathMin(low,nqRates[j].low);count++;}
     }
   int tfMinutes=PeriodSeconds(STRATEGY_TF)/60;
   if(tfMinutes<1)return false;
   if(requireFull && count!=(endUTC*60/tfMinutes))return false;
   return count>=1 && high<DBL_MAX && low> -DBL_MAX;
  }

bool NQ_EvaluateSignal(const int i,int &side,double &stop,double &quality)
  {
   side=0;stop=0.;quality=0.;
   if(i<WARM_BARS || i+1>=nqN || nqAtr[i]<=0.)return false;
   double o=nqRates[i].open,c=nqRates[i].close,h=nqRates[i].high,l=nqRates[i].low;
   double a=nqAtr[i],body=NQ_Body(i),fast=nqEma21[i],slow=nqEma55[i];
   double pv=0.,riskMin=.12,riskMax=4.,buffer=.12,level=0.;
   if(STRATEGY_ID==0 || STRATEGY_ID==1 || STRATEGY_ID==9)
     {
   // EMA21 pullback (all frozen signals). EMA+RSI+MACD applies on top.
   if(fast>slow && l<fast && c>fast && body>.17)side=1;
   else if(fast<slow && h>fast && c<fast && body<-.17)side=-1;
   if(side==0)return false;
   level=fast;
   riskMax=3.;
   if(STRATEGY_ID==1 || STRATEGY_ID==9)
     {
      if(side>0 && !(nqRsi14[i]>52.&&nqRsi14[i]<78.&&nqMacdHist[i]>0.))return false;
      if(side<0 && !(nqRsi14[i]>22.&&nqRsi14[i]<48.&&nqMacdHist[i]<0.))return false;
     }
   double rv=NQ_Clamp(nqRvol[i]/1.8);
   quality=.40*NQ_Clamp(MathAbs(body)/.7)+.30*NQ_Clamp(MathAbs(c-fast)/a)+.30*rv;
     }
   else if(STRATEGY_ID==2)
     {
   // HULL21_PULLBACK: HMA21=WMA5(2*WMA10 - WMA21), with EMA55 trend.
   double hull=NQ_HMA21(i),old=NQ_HMA21(i-1);
   if(hull==EMPTY_VALUE || old==EMPTY_VALUE)return false;
   if(hull>old && c>hull && l<hull && c>slow && body>.15)side=1;
   else if(hull<old && c<hull && h>hull && c<slow && body<-.15)side=-1;
   level=hull;riskMax=3.;quality=MathMin(1.,MathAbs(body));
     }
   else if(STRATEGY_ID==3)
     {
   // Archive M12: Asia 00:00-05:59 UTC COMPLETE 360-minute window.
   int hour=NQ_UtcHour(nqRates[i].time);
   if(hour<7 || hour>=19)return false;
   double ah,al;
   if(!NQ_AsiaRange(i,6,true,ah,al))return false;
   if(l<al-.08*a && c>al+.03*a && body>.14){side=1;level=al;}
   else if(h>ah+.08*a && c<ah-.03*a && body<-.14){side=-1;level=ah;}
   riskMin=.15;quality=MathMin(1.,MathAbs(body));
     }
   else if(STRATEGY_ID==4)
     {
   // INSIDE_MOTHER_BREAK: bar(i-1) strictly inside bar(i-2).
   if(i<2 || !(nqRates[i-1].high<nqRates[i-2].high &&
                   nqRates[i-1].low>nqRates[i-2].low))return false;
   double top=nqRates[i-2].high,bottom=nqRates[i-2].low;
   if(c>top+.05*a && body>.18){side=1;level=bottom;}
   else if(c<bottom-.05*a && body<-.18){side=-1;level=top;}
   quality=MathMin(1.,MathAbs(body));
     }
   else if(STRATEGY_ID==5)
     {
   // VOL_COMPRESSION_RELEASE: prior 6 TR vs 20 before those six.
   if(i<27)return false;
   double shortTR=0.,oldTR=0.;
   for(int k=1;k<=6;k++)shortTR+=NQ_TrueRange(i-k);
   for(int k=7;k<=26;k++)oldTR+=NQ_TrueRange(i-k);
   shortTR/=6.;oldTR/=20.;
   if(shortTR<=0.||shortTR>.72*oldTR || h-l<1.4*shortTR)return false;
   double top=NQ_RollHigh(i-1,8),bottom=NQ_RollLow(i-1,8);
   if(c>top+.08*a && body>.34){side=1;level=top;}
   else if(c<bottom-.08*a && body<-.34){side=-1;level=bottom;}
   quality=MathMin(1.,MathAbs(body));
     }
   else if(STRATEGY_ID==6)
     {
   // Kaufman efficiency ratio 20 + closed-candle 12-bar breakout.
   if(i<21)return false;
   double path=0.;
   for(int k=i-19;k<=i;k++)path+=MathAbs(nqRates[k].close-nqRates[k-1].close);
   if(path<=0.)return false;
   double er=MathAbs(c-nqRates[i-20].close)/path;
   if(er<.38)return false;
   double top=NQ_RollHigh(i-1,12),bottom=NQ_RollLow(i-1,12);
   if(c>top+.10*a && body>.30){side=1;level=top;}
   else if(c<bottom-.10*a && body<-.30){side=-1;level=bottom;}
   quality=MathMin(1.,MathAbs(body));
     }
   else if(STRATEGY_ID==7 || STRATEGY_ID==8)
     {
   // Shock Exhaustion: last bar range>=1.8 ATR(prev) and large body.
   if(i<1 || nqAtr[i-1]<=0.)return false;
   double shockSpan=nqRates[i-1].high-nqRates[i-1].low;
   double prevBody=NQ_Body(i-1);
   if(shockSpan<1.8*nqAtr[i-1])return false;
   double mid=(nqRates[i-1].high+nqRates[i-1].low)/2.;
   if(prevBody<-.55 && c>mid && body>.22 && c>o)
     {side=1;level=nqRates[i-1].low;}
   else if(prevBody>.55 && c<mid && body<-.22 && c<o)
     {side=-1;level=nqRates[i-1].high;}
   quality=MathMin(1.,MathAbs(body));
     }
   else if(STRATEGY_ID==10)
     {
   // UTC daily VWAP + EMA21/EMA55 + relative tick-volume proxy.
   int hutc=NQ_UtcHour(nqRates[i].time);
   if(hutc<7 || hutc>=20 || i<1 || NQ_UtcDay(nqRates[i].time)!=NQ_UtcDay(nqRates[i-1].time))return false;
   if(nqRvol[i]<.7)return false;
   if(fast>slow && nqRates[i-1].close<nqVwap[i-1]-.08*a &&
      c>nqVwap[i]+.06*a && body>.20)
     {side=1;level=nqRates[i-1].low;}
   else if(fast<slow && nqRates[i-1].close>nqVwap[i-1]+.08*a &&
           c<nqVwap[i]-.06*a && body<-.20)
     {side=-1;level=nqRates[i-1].high;}
   quality=MathMin(1.,MathAbs(body));
     }
   else if(STRATEGY_ID==11)
     {
   // Asia 00:00..06:59 UTC structure, 07:00..12:59 UTC trend breakout.
   int hutc=NQ_UtcHour(nqRates[i].time);
   if(hutc<7 || hutc>=13 || i<1)return false;
   double ah,al;
   if(!NQ_AsiaRange(i,7,false,ah,al))return false;
   if(nqRates[i-1].close<=ah && c>ah+.10*a && fast>slow && body>.25)
     {side=1;level=nqRates[i-1].low;}
   else if(nqRates[i-1].close>=al && c<al-.10*a && fast<slow && body<-.25)
     {side=-1;level=nqRates[i-1].high;}
   quality=MathMin(1.,MathAbs(body));
     }
   if(side==0)return false;
   stop= (side>0?MathMin(l,level)-buffer*a:MathMax(h,level)+buffer*a);
   double risk=NQ_InitialRisk(i,side,stop);
   if(!(risk>=riskMin*a && risk<=riskMax*a))return false;
   if(STRATEGY_ID==9 && InpCostPerOunceAssumed/risk>.10)return false; // cost/initial stop gate
   return true;
  }

// INDICADOR: zero ordens. VWAP v1.22 look/feel for point accounting.
struct NQVirtual
  {
   bool active;
   int direction;
   datetime entryTime;
   int entryShift;
   double entry;
   double stop;
   double target;
   double atr;
   int barsHeld;
  };

string nqPrefix="";
datetime nqLastBarOpen=0;
datetime nqLastAlarm=0;

string NQ_PointsText(const double value)
  {
   long n=(long)MathRound(value);
   return (n>0?"+":"")+IntegerToString(n)+" pts";
  }

void NQ_Text(const string key,const datetime when,const double price,
             const string label,const color col,const int fontsize=8)
  {
   string name=nqPrefix+key;
   if(!ObjectCreate(0,name,OBJ_TEXT,0,when,price))return;
   ObjectSetString(0,name,OBJPROP_TEXT,label);
   ObjectSetString(0,name,OBJPROP_FONT,"Tahoma");
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,fontsize);
   ObjectSetInteger(0,name,OBJPROP_COLOR,col);
   ObjectSetInteger(0,name,OBJPROP_ANCHOR,ANCHOR_UPPER);
   ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
  }

// Exact visual structure of VWAP 1.22: anchored at chart upper right.
void NQ_PanelLabel(const string key,const int y,const string caption,
                   const color col,const int fontSize=9)
  {
   string name=nqPrefix+"HUD_"+key;
   if(!ObjectCreate(0,name,OBJ_LABEL,0,0,0))return;
   ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_RIGHT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_ANCHOR,ANCHOR_RIGHT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,15);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,name,OBJPROP_COLOR,col);
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,fontSize);
   ObjectSetString(0,name,OBJPROP_FONT,"Tahoma");
   ObjectSetString(0,name,OBJPROP_TEXT,caption);
   ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
  }

void NQ_PriceLine(const string key,const datetime start,const datetime end,
                  const double level,const color col,const ENUM_LINE_STYLE style)
  {
   string name=nqPrefix+"LEVEL_"+key;
   if(!ObjectCreate(0,name,OBJ_TREND,0,start,level,end,level))return;
   ObjectSetInteger(0,name,OBJPROP_COLOR,col);
   ObjectSetInteger(0,name,OBJPROP_STYLE,style);
   ObjectSetInteger(0,name,OBJPROP_WIDTH,1);
   ObjectSetInteger(0,name,OBJPROP_RAY_LEFT,false);
   ObjectSetInteger(0,name,OBJPROP_RAY_RIGHT,false);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
  }

void NQ_ActiveLines(const NQVirtual &p,const datetime now)
  {
   if(!InpShowEntrySLTP || !p.active)return;
   int seconds=PeriodSeconds(_Period);
   if(seconds<=0)seconds=60;
   datetime until=now+(datetime)(seconds*5);
   if(until<=p.entryTime)until=p.entryTime+(datetime)(seconds*6);
   NQ_PriceLine("TP",p.entryTime,until,p.target,clrLimeGreen,STYLE_DASH);
   NQ_PriceLine("SL",p.entryTime,until,p.stop,clrTomato,STYLE_DOT);
   NQ_PriceLine("ENTRY",p.entryTime,until,p.entry,clrDodgerBlue,STYLE_DOT);
   NQ_Text("ACTIVE_TP",until,p.target,"TP "+DoubleToString(p.target,_Digits),clrLimeGreen);
   NQ_Text("ACTIVE_SL",until,p.stop,"SL "+DoubleToString(p.stop,_Digits),clrTomato);
   NQ_Text("ACTIVE_ENTRY",until,p.entry,"ENTRADA "+DoubleToString(p.entry,_Digits),clrDodgerBlue);
  }

void NQ_ExitMark(const NQVirtual &p,const int closeIndex,const double points,
                 const bool tpHit,const bool stopHit,const bool expired)
  {
   if(p.entryShift>InpHistoryBars)return;
   string key=IntegerToString((long)p.entryTime);
   // Both BUY and SELL outcomes are displayed BELOW their entry arrow.
   // Entry-price reference is frozen at next-candle OPEN; neither the arrow
   // nor the RESULT label moves as that candle later makes new extremes.
   double y=(p.direction>0 ? p.entry-1.25*p.atr :
                               p.entry+0.26*p.atr);
   if(InpShowOutcomeText)
      NQ_Text("PTS_"+key,p.entryTime,y,NQ_PointsText(points),
               (points>0?clrLimeGreen:(points<0?clrTomato:clrSilver)),8);
   if(InpShowExitMark)
     {
      string marker=(stopHit?"SL":(tpHit?"TP":"TIME"));
      color col=(stopHit?clrTomato:(tpHit?clrLimeGreen:clrSilver));
      double exitPrice=(p.direction>0 ? nqRates[closeIndex].low-0.28*p.atr :
                           nqRates[closeIndex].high+0.28*p.atr);
      NQ_Text("EXIT_"+key,nqRates[closeIndex].time,exitPrice,marker,col,8);
     }
  }


// -------- PRICE STRUCTURE --------
// Swing confirmed ONLY after InpSwingRight CLOSED candles have elapsed.
// A confirmed pivot may be plotted from its pivot candle but is NOT
// considered known until those right-side candles have closed.
bool NQ_IsSwingLow(const int pivot,const int lastClosed)
  {
   if(pivot<InpSwingLeft || pivot+InpSwingRight>lastClosed)return false;
   double v=nqRates[pivot].low;
   for(int k=1;k<=InpSwingLeft;k++)if(nqRates[pivot-k].low<=v)return false;
   for(int k=1;k<=InpSwingRight;k++)if(nqRates[pivot+k].low<v)return false;
   return true;
  }
bool NQ_IsSwingHigh(const int pivot,const int lastClosed)
  {
   if(pivot<InpSwingLeft || pivot+InpSwingRight>lastClosed)return false;
   double v=nqRates[pivot].high;
   for(int k=1;k<=InpSwingLeft;k++)if(nqRates[pivot-k].high>=v)return false;
   for(int k=1;k<=InpSwingRight;k++)if(nqRates[pivot+k].high>v)return false;
   return true;
  }
void NQ_StructureLine(const string key,const datetime t1,const double p1,
                      const datetime t2,const double p2,const color col,
                      const ENUM_LINE_STYLE lineStyle=STYLE_SOLID)
  {
   if(t2<=t1)return;
   const string name=nqPrefix+"STRUCT_"+key;
   if(!ObjectCreate(0,name,OBJ_TREND,0,t1,p1,t2,p2))return;
   ObjectSetInteger(0,name,OBJPROP_COLOR,col);
   ObjectSetInteger(0,name,OBJPROP_WIDTH,InpStructureLineWidth);
   ObjectSetInteger(0,name,OBJPROP_STYLE,lineStyle);
   ObjectSetInteger(0,name,OBJPROP_RAY_LEFT,false);
   ObjectSetInteger(0,name,OBJPROP_RAY_RIGHT,true);
   ObjectSetInteger(0,name,OBJPROP_BACK,true);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
  }
void NQ_DrawStructure()
  {
   if(!InpShowStructure || nqN<=InpSwingLeft+InpSwingRight+5)return;
   const int lastClosed=nqN-2;
   const int latestPivot=lastClosed-InpSwingRight;
   if(latestPivot<=InpSwingLeft)return;
   const int oldest=MathMax(InpSwingLeft,latestPivot-InpStructureLookbackBars+1);
   const double price=nqRates[lastClosed].close;
   int support=-1,resistance=-1;
   int recentLow=-1,olderHigherLow=-1;
   int recentHigh=-1,olderLowerHigh=-1;
   for(int i=latestPivot;i>=oldest;i--)
     {
      if(NQ_IsSwingLow(i,lastClosed))
        {
         if(recentLow<0)recentLow=i;
         else if(olderHigherLow<0 && nqRates[i].low<nqRates[recentLow].low)
            olderHigherLow=i; // Low2 > Low1 -> rising trendline
         if(nqRates[i].low<=price &&
            (support<0 || nqRates[i].low>nqRates[support].low))
            support=i; // nearest confirmed LOW below current price
        }
      if(NQ_IsSwingHigh(i,lastClosed))
        {
         if(recentHigh<0)recentHigh=i;
         else if(olderLowerHigh<0 && nqRates[i].high>nqRates[recentHigh].high)
            olderLowerHigh=i; // High2 < High1 -> falling trendline
         if(nqRates[i].high>=price &&
            (resistance<0 || nqRates[i].high<nqRates[resistance].high))
            resistance=i; // nearest confirmed HIGH above current price
        }
     }
   const int seconds=MathMax(60,PeriodSeconds(_Period));
   const datetime now=nqRates[nqN-1].time;
   const datetime until=now+(datetime)(seconds*6);
   if(InpShowSupportResistance)
     {
      if(support>=0)
        {
         const double v=nqRates[support].low;
         NQ_StructureLine("SUP",nqRates[support].time,v,until,v,
                          clrSeaGreen,STYLE_DASH);
         if(InpShowStructureLabels)
            NQ_Text("STRUCT_SUPPORT",until,v,"SUP "+DoubleToString(v,_Digits),clrSeaGreen,8);
        }
      if(resistance>=0)
        {
         const double v=nqRates[resistance].high;
         NQ_StructureLine("RES",nqRates[resistance].time,v,until,v,
                          clrIndianRed,STYLE_DASH);
         if(InpShowStructureLabels)
            NQ_Text("STRUCT_RESISTANCE",until,v,"RES "+DoubleToString(v,_Digits),clrIndianRed,8);
        }
     }
   if(InpShowLTA && recentLow>=0 && olderHigherLow>=0)
     {
      NQ_StructureLine("LTA",nqRates[olderHigherLow].time,
        nqRates[olderHigherLow].low,nqRates[recentLow].time,
        nqRates[recentLow].low,clrDodgerBlue,STYLE_SOLID);
      if(InpShowStructureLabels)
        {
         double dt=(double)(nqRates[recentLow].time-nqRates[olderHigherLow].time);
         if(dt>0)
           {
            double projected=nqRates[recentLow].low+
                 (nqRates[recentLow].low-nqRates[olderHigherLow].low)*
                 ((double)(until-nqRates[recentLow].time)/dt);
            NQ_Text("STRUCT_LTA",until,projected,"LTA",clrDodgerBlue,8);
           }
        }
     }
   if(InpShowLTB && recentHigh>=0 && olderLowerHigh>=0)
     {
      NQ_StructureLine("LTB",nqRates[olderLowerHigh].time,
        nqRates[olderLowerHigh].high,nqRates[recentHigh].time,
        nqRates[recentHigh].high,clrOrange,STYLE_SOLID);
      if(InpShowStructureLabels)
        {
         double dt=(double)(nqRates[recentHigh].time-nqRates[olderLowerHigh].time);
         if(dt>0)
           {
            double projected=nqRates[recentHigh].high+
                 (nqRates[recentHigh].high-nqRates[olderLowerHigh].high)*
                 ((double)(until-nqRates[recentHigh].time)/dt);
            NQ_Text("STRUCT_LTB",until,projected,"LTB",clrOrange,8);
           }
        }
     }
  }

int OnInit()
  {
   int seconds=PeriodSeconds(_Period);
   // All MT5 native minute TF M1, M2, M3, M4, M5, M6, M10, M12, M15,
   // M20, M30, plus H1; independent per-chart timeframe, NOT fixed M15/M30.
   if(seconds<60 || seconds>3600 || seconds%60!=0)
     {
      Print(STRATEGY_LABEL,": somente timeframes de M1 ate H1.");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(InpHistoryBars<1 || InpTargetR<=0 ||
      InpMaxHoldingBars<1 || InpArrowOffsetATR<=0 ||
      InpSimulatedLots<0 || InpMinBarsBetweenEntries<0 ||
      InpSwingLeft<1 || InpSwingRight<1 ||
      InpStructureLookbackBars<30 || InpStructureLineWidth<1 ||
      InpStructureLineWidth>5)
      return INIT_PARAMETERS_INCORRECT;
   if(!SetIndexBuffer(0,NqBuyArrows,INDICATOR_DATA))return INIT_FAILED;
   if(!SetIndexBuffer(1,NqSellArrows,INDICATOR_DATA))return INIT_FAILED;
   ArraySetAsSeries(NqBuyArrows,true);
   ArraySetAsSeries(NqSellArrows,true);
   PlotIndexSetInteger(0,PLOT_ARROW,233);
   PlotIndexSetInteger(1,PLOT_ARROW,234);
   PlotIndexSetDouble(0,PLOT_EMPTY_VALUE,EMPTY_VALUE);
   PlotIndexSetDouble(1,PLOT_EMPTY_VALUE,EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME,"NEXUS "+STRATEGY_LABEL+" | RESULTADOS v6");
   nqPrefix="NQ122V5_"+IntegerToString((long)ChartID())+"_"+
            IntegerToString((long)GetTickCount())+"_";
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   ObjectsDeleteAll(0,nqPrefix,0,-1);
  }

int OnCalculate(const int rates_total,const int prev_calculated,
                const datetime &time[],const double &open[],
                const double &high[],const double &low[],
                const double &close[],const long &tick_volume[],
                const long &volume[],const int &spread[])
  {
   if(rates_total<WARM_BARS+6)return 0;
   ArraySetAsSeries(time,true);
   if(prev_calculated>0 && nqLastBarOpen==time[0])return rates_total;
   const bool firstPass=(nqLastBarOpen==0 || prev_calculated==0);
   if(!NQ_LoadIndicators(rates_total))return prev_calculated;
   if(nqN<WARM_BARS+6)return prev_calculated;
   // If the terminal and copied bars are not aligned, never paint incorrect
   // history or report arbitrary point outcomes.
   if(nqRates[nqN-1].time!=time[0])
     {
      Print("NQ : terminal bars not aligned, skip stale data.");
      return prev_calculated;
     }
   nqLastBarOpen=time[0];
   ArrayInitialize(NqBuyArrows,EMPTY_VALUE);
   ArrayInitialize(NqSellArrows,EMPTY_VALUE);
   ObjectsDeleteAll(0,nqPrefix,0,-1);
   NQVirtual p;
   p.active=false;
   bool pending=false;
   int pendingSide=0;
   double pendingSL=0.,pendingATR=0.;
   datetime pendingSignalTime=0;
   int lastExitIndex=-1000000,lastEntryIndex=-1000000;
   int greens=0,reds=0,neutral=0;
   double pointsTotal=0.,grossPositive=0.,grossNegative=0.;
   double maxDDPoints=0.,equityPeak=0.;
   double moneyTotal=0.;
   bool moneyPossible=true;
   bool playAlert=false;
   int alertSide=0;
   // Trades replayed from OLD to NEW, with no OHLC inspection of current bar.
   // The user sets the number of CLOSED candles to display. Calculate
   // at most that window; warmup candles do NOT create phantom P/L.
   const int firstVisibleEntry=MathMax(WARM_BARS,nqN-1-InpHistoryBars);
   for(int i=MathMax(WARM_BARS,firstVisibleEntry-1);i<nqN;i++)
     {
      // Pending signal i-1 -> execution at known OPEN of bar i.
      if(pending)
        {
         pending=false;
         const double entry=nqRates[i].open;
         const double risk=(double)pendingSide*(entry-pendingSL);
         if(!p.active && risk>MathMax(2.*_Point,.10*pendingATR))
           {
            p.active=true;
            p.direction=pendingSide;
            p.entryTime=nqRates[i].time;
            p.entryShift=iBarShift(_Symbol,_Period,p.entryTime,true);
            p.entry=entry;
            p.stop=pendingSL;
            p.target=NormalizeDouble(entry+(double)p.direction*InpTargetR*risk,_Digits);
            p.atr=pendingATR;
            p.barsHeld=0;
            lastEntryIndex=i;
            if(p.entryShift>=0 && p.entryShift<rates_total &&
               p.entryShift<=InpHistoryBars)
              {
               const double offset=MathMax(3.*_Point,InpArrowOffsetATR*p.atr);
               if(p.direction>0)
                  NqBuyArrows[p.entryShift]=entry-offset;
               else
                  NqSellArrows[p.entryShift]=entry+offset;
              }
            if(i==nqN-1 && !firstPass && nqLastAlarm!=p.entryTime)
              {
               nqLastAlarm=p.entryTime;
               playAlert=true;
               alertSide=p.direction;
              }
           }
        }
      if(i==nqN-1)break; // Current forming candle has NO finished outcome.
      if(p.active)
        {
         p.barsHeld++;
         const bool stopHit=(p.direction>0 ?
             nqRates[i].low<=p.stop : nqRates[i].high>=p.stop);
         const bool targetHit=(p.direction>0 ?
             nqRates[i].high>=p.target : nqRates[i].low<=p.target);
         const bool timeout=(p.barsHeld>=InpMaxHoldingBars);
         bool finished=false,realTP=false,realSL=false,expired=false;
         double exitPrice=0.;
         if(stopHit)
           {
            exitPrice=(p.direction>0 ? MathMin(nqRates[i].open,p.stop) :
                                         MathMax(nqRates[i].open,p.stop));
            finished=true;realSL=true; // If SL and TP hit same candle: SL first.
           }
         else if(targetHit)
           {
            exitPrice=p.target;
            finished=true;realTP=true;
           }
         else if(timeout)
           {
            exitPrice=nqRates[i].close;
            finished=true;expired=true;
           }
         if(finished)
           {
            const double pts=(double)p.direction*(exitPrice-p.entry)/_Point;
            pointsTotal+=pts;
            if(pts>0){greens++;grossPositive+=pts;}
            else if(pts<0){reds++;grossNegative-=pts;}
            else neutral++;
            equityPeak=MathMax(equityPeak,pointsTotal);
            maxDDPoints=MathMax(maxDDPoints,equityPeak-pointsTotal);
            // Optional money is gross/not net and uses Symbol contract settings.
            if(InpSimulatedLots>0)
              {
               double money=0.0;
               ENUM_ORDER_TYPE direction=(p.direction>0?ORDER_TYPE_BUY:ORDER_TYPE_SELL);
               if(OrderCalcProfit(direction,_Symbol,InpSimulatedLots,p.entry,
                                  exitPrice,money))moneyTotal+=money;
               else moneyPossible=false;
              }
            if(p.entryShift>=0)
               NQ_ExitMark(p,i,pts,realTP,realSL,expired);
            p.active=false;
            lastExitIndex=i;
           }
        }
      // One position per strategy, as in the historical research simulator.
      if(p.active || pending || i<=lastExitIndex+InpMinBarsBetweenEntries)continue;
      if(i-lastEntryIndex<InpMinBarsBetweenEntries)continue;
      int side=0;
      double stop=0.,quality=0.;
      if(NQ_EvaluateSignal(i,side,stop,quality))
        {
         pending=true;
         pendingSide=side;
         pendingSL=stop;
         pendingATR=nqAtr[i];
         pendingSignalTime=nqRates[i].time;
        }
     }
   if(p.active)NQ_ActiveLines(p,nqRates[nqN-1].time);
   NQ_DrawStructure(); // confirmed pivots ONLY; structure is visual, signals unchanged
   if(InpShowStatistics)
     {
      const int closed=greens+reds+neutral;
      const color resultColor=(pointsTotal>=0?clrLimeGreen:clrTomato);
      NQ_PanelLabel("TITLE",16,"NEXUS "+STRATEGY_LABEL+"  |  RESULTADOS",clrWhite,9);
      NQ_PanelLabel("G",37,"GREEN: "+IntegerToString(greens),clrLimeGreen,9);
      NQ_PanelLabel("R",55,"RED: "+IntegerToString(reds),clrTomato,9);
      NQ_PanelLabel("PTS",76,"TOTAL: "+NQ_PointsText(pointsTotal),resultColor,10);
      if(InpSimulatedLots>0)
        {
         string msg="LUCRO BRUTO EST.: "+
          (moneyPossible?((moneyTotal>=0?"+":"")+DoubleToString(moneyTotal,2)+" "+
              AccountInfoString(ACCOUNT_CURRENCY)):"INDISPONIVEL");
         NQ_PanelLabel("CASH",95,msg,(moneyTotal>=0?clrLimeGreen:clrTomato),8);
        }
      else
         NQ_PanelLabel("CASH",95,"LUCRO FINANCEIRO: sem lote definido",clrSilver,8);
      NQ_PanelLabel("COUNT",114,"Fechadas: "+IntegerToString(closed)+
                   " | Aberta: "+(p.active?"1":"0"),clrSilver,8);
      double rate=(closed>0?100.*greens/closed:0.);
      string pf=(grossNegative>0?DoubleToString(grossPositive/grossNegative,2):"n/d");
      NQ_PanelLabel("PF",132,"Acerto "+DoubleToString(rate,1)+"% | PF "+pf+
                    " | DD "+DoubleToString(maxDDPoints,0)+" pts",clrSilver,8);
      NQ_PanelLabel("NOTE",151,"Simulado bruto | "+EnumToString(_Period)+" | "+
                    IntegerToString(MathMin(InpHistoryBars,nqN-1))+" candles | TP "+
                    DoubleToString(InpTargetR,1)+"R",clrSilver,7);
      if(p.active)
         NQ_PanelLabel("PLAN",169,(p.direction>0?"COMPRA":"VENDA")+
                   " @ "+DoubleToString(p.entry,_Digits)+
                   " | SL "+DoubleToString(p.stop,_Digits)+
                   " | TP "+DoubleToString(p.target,_Digits),clrDodgerBlue,8);
     }
   if(playAlert)
     {
      if(InpShowAlerts)Alert("NEXUS "+STRATEGY_LABEL+" "+_Symbol+" "+
                            EnumToString(_Period)+(alertSide>0?" COMPRA":" VENDA"));
      if(InpPushAlerts && !MQLInfoInteger(MQL_TESTER))
         SendNotification("NEXUS "+STRATEGY_LABEL+" "+_Symbol+
                          (alertSide>0?" COMPRA":" VENDA"));
     }
   ChartRedraw(0);
   return rates_total;
  }
