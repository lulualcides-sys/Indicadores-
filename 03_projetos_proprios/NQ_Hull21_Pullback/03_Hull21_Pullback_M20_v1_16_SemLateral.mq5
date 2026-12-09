// NEXUS QUANT - SOURCE CONVERSION FOR MT5 STRATEGY TESTER
// RESEARCH ONLY. Source updated for small account; verify in MetaEditor and demo before live.
// This is a new MQL5 translation from historical Python signals.
// HISTORICAL ONLY: M12/M20 EXCLUDED from CURRENT TF POLICY M1/M5/M15/M30.
#define STRATEGY_ID 2
#define STRATEGY_TF PERIOD_M20
#define STRATEGY_MAGIC 26111302
#define STRATEGY_LABEL "NQ12 HULL21_PULLBACK"

// NEXUS QUANT XAUUSD — independent research EA conversion
// Python OHLC strategy translated for MetaTrader 5 Strategy Tester.
// Original historical Python results are NOT verified in this MQL5 port.
#property copyright "Nexus Quant - research translation"
#property version "1.16"
#property strict
#property description "v1.16: filtro de LATERALIZACAO por ADX(14) (padrao 30)."
#property description "Hull21 M20: 10% target risk; optional forced broker minimum lot; mandatory broker SL."
#include <Trade/Trade.mqh>

#define HISTORY_BARS 2700
#define WARM_BARS 240
#define RUNNER_MINUTES 5760
#define TEST_STRATEGY_ID STRATEGY_ID
#define TEST_STRATEGY_TF STRATEGY_TF

input group "01 - XAUUSD research / execution"
input bool InpEnableOrders = true;
input bool InpAllowReal = false;           // LIVE explicitly disabled by default
input bool InpBlockOtherSymbolPositions = true; // prevents independent EAs colliding in netting accounts
input double InpMaxDailyEquityLossPct = 2.00; // 0=desativa bloqueio diario; >0=percentual escolhido pelo usuario, sem teto fixo
input double InpRiskPercent = 10.0;      // target percentage of equity per original stop
input double InpFixedLots = 0.0;        // 0 means conservative risk sizing
input double InpMaxLot = 0.03;     // hard cap; forced minimum never exceeds this cap
input int InpMaxSpreadBrokerPoints = 0;  // 0: disable (no extra spread filter vs Python)
input int InpSlippageBrokerPoints = 30;
input double InpCostPerOunceAssumed = 1.20; // ONLY candidate #10's research signal
input int InpServerUtcOffsetHours = 0; // broker server time minus UTC, adjust for DST
input bool InpShowDiagnostics = true;
input bool InpForceMinLotWhenRiskExceeded = true; // if true, broker minimum may exceed 10% target risk
input int InpADXMin = 30; // Filtro lateral: so entra com ADX(14) >= X (0 = desliga)
input group "02 - Saida para lotes pequenos"
input bool InpSmallVolumeSingleTP = true; // if <3 broker-min lots, use ONE full exit instead of blocking
input double InpSmallVolumeTP_R = 1.50;  // full take-profit at 1.5 x initial stop distance
input group "03 - Simulation management"
// Broker SL mandatory, cannot be disabled via input.
// Always one position per magic. Signals and their original stop placement are unchanged.
// If enabled, force broker minimum when calculated risk-sized volume is below minimum. Actual risk can exceed target.

CTrade nqTrade;
MqlRates nqRates[];
int nqN=0;
double nqAtr[], nqEma21[], nqEma55[], nqRvol[], nqVwap[];
double nqRsi14[], nqMacdHist[];
double nqAdx[];
datetime nqCurrentBar=0;
long nqPositionTicket=0;
double nqEntry=0., nqRisk=0., nqInitialVolume=0.;
int nqSide=0, nqTpStage=0, nqBarsHeld=0;
int nqLastSignalUtcDay=-1;
bool nqWasPosition=false;
bool nqConfigReady=true; // A bad old .set must NOT make the EA disappear. Invalid settings disable orders.

double NQ_ActiveRiskPct()
  {return (InpRiskPercent>0. ? MathMin(InpRiskPercent,10.0) : 0.);}
double NQ_ActiveDailyBrakePct()
  {return InpMaxDailyEquityLossPct;} // sem limitar a 2%; 0 desativa trava diaria

int NQ_UtcDay(datetime brokerTime)
  {
   datetime t=brokerTime-InpServerUtcOffsetHours*3600;
   MqlDateTime v; TimeToStruct(t,v);
   return v.year*10000+v.mon*100+v.day;
  }
int NQ_UtcHour(datetime brokerTime)
  {
   MqlDateTime v; TimeToStruct(brokerTime-InpServerUtcOffsetHours*3600,v);
   return v.hour;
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

bool NQ_LoadIndicators()
  {
   ArraySetAsSeries(nqRates,false);
   nqN=CopyRates(_Symbol,STRATEGY_TF,0,HISTORY_BARS,nqRates);
   if(nqN<WARM_BARS+5) return false;
   ArraySetAsSeries(nqRates,false);
   ArrayResize(nqAtr,nqN);ArrayResize(nqEma21,nqN);
   ArrayResize(nqEma55,nqN);ArrayResize(nqRvol,nqN);
   ArrayResize(nqVwap,nqN);ArrayResize(nqRsi14,nqN);
   ArrayResize(nqMacdHist,nqN);ArrayResize(nqAdx,nqN);
   double pdmS=0.,mdmS=0.;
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
      // ADX(14), suavizacao de Wilder (1/14) - igual ao backtest
      if(i==0)nqAdx[i]=0.;
      else
        {
         double up=nqRates[i].high-nqRates[i-1].high,dn=nqRates[i-1].low-nqRates[i].low;
         double pdm=(up>dn && up>0.?up:0.),mdm=(dn>up && dn>0.?dn:0.);
         pdmS=NQ_EMA_Step(pdmS,pdm,1./14.);mdmS=NQ_EMA_Step(mdmS,mdm,1./14.);
         double at=MathMax(nqAtr[i],1e-9),pdi=100.*pdmS/at,mdi=100.*mdmS/at;
         double dx=100.*MathAbs(pdi-mdi)/MathMax(pdi+mdi,1e-9);
         nqAdx[i]=NQ_EMA_Step(nqAdx[i-1],dx,1./14.);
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
   if(side!=0 && InpADXMin>0 && nqAdx[i]<InpADXMin)
     {
      if(InpShowDiagnostics)Print("NQ12: sinal Hull21 ignorado - mercado LATERAL (ADX ",DoubleToString(nqAdx[i],1)," < ",InpADXMin,")");
      return false;
     }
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

long NQ_FindPosition()
  {
   for(int k=PositionsTotal()-1;k>=0;k--)
     {
      ulong ticket=PositionGetTicket(k);
      if(ticket==0 || !PositionSelectByTicket(ticket))continue;
      if(PositionGetString(POSITION_SYMBOL)==_Symbol &&
         (ulong)PositionGetInteger(POSITION_MAGIC)==STRATEGY_MAGIC)
         return (long)ticket;
     }
   return 0;
  }
string NQ_Key(const string label)
  {return "NQ12_"+IntegerToString((long)AccountInfoInteger(ACCOUNT_LOGIN))+"_"+
    IntegerToString((long)STRATEGY_MAGIC)+"_"+label;}
void NQ_Save()
  {
   GlobalVariableSet(NQ_Key("ticket"),(double)nqPositionTicket);
   GlobalVariableSet(NQ_Key("entry"),nqEntry);
   GlobalVariableSet(NQ_Key("risk"),nqRisk);
   GlobalVariableSet(NQ_Key("volume"),nqInitialVolume);
   GlobalVariableSet(NQ_Key("side"),(double)nqSide);
   GlobalVariableSet(NQ_Key("stage"),(double)nqTpStage);
   GlobalVariableSet(NQ_Key("bars"),(double)nqBarsHeld);
   GlobalVariableSet(NQ_Key("signalday"),(double)nqLastSignalUtcDay);
  }
void NQ_Restore()
  {
   nqPositionTicket=NQ_FindPosition();
   if(GlobalVariableCheck(NQ_Key("signalday")))
      nqLastSignalUtcDay=(int)GlobalVariableGet(NQ_Key("signalday"));
   if(nqPositionTicket==0)return;
   if(!PositionSelectByTicket((ulong)nqPositionTicket))return;
   nqEntry=PositionGetDouble(POSITION_PRICE_OPEN);
   nqSide=PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY?1:-1;
   nqRisk=MathAbs(nqEntry-PositionGetDouble(POSITION_SL));
   nqInitialVolume=PositionGetDouble(POSITION_VOLUME);
   nqBarsHeld=0;
   // Terminal global variables are NOT migrated into the VPS from the local PC.
   // Old stage values may refer to a different position. Trust only a matching ticket.
   bool sameTicket=(GlobalVariableCheck(NQ_Key("ticket")) &&
                    (long)GlobalVariableGet(NQ_Key("ticket"))==nqPositionTicket);
   if(sameTicket && GlobalVariableCheck(NQ_Key("risk")) &&
      GlobalVariableGet(NQ_Key("risk"))>0. && GlobalVariableCheck(NQ_Key("stage")))
     {
      nqRisk=GlobalVariableGet(NQ_Key("risk"));
      nqInitialVolume=GlobalVariableCheck(NQ_Key("volume"))?GlobalVariableGet(NQ_Key("volume")):
                      PositionGetDouble(POSITION_VOLUME);
      nqTpStage=(int)GlobalVariableGet(NQ_Key("stage"));
      nqBarsHeld=GlobalVariableCheck(NQ_Key("bars"))?(int)GlobalVariableGet(NQ_Key("bars")):0;
     }
   else
     {
      // Preserve all broker-side SL/TP orders, but do NOT guess the previous EA
      // stage or send any discretionary exits for a position with unknown state.
      nqTpStage=-2;
      Print("NQ12: pre-existing position after migration; management state unavailable. ",
            "Broker SL/TP preserved; no automated exits until manual review.");
     }
  }
void NQ_Reset()
  {
   nqPositionTicket=0;nqEntry=0.;nqRisk=0.;nqSide=0;
   nqTpStage=0;nqBarsHeld=0;nqInitialVolume=0.;
   NQ_Save();
  }

double NQ_VolumeStep()
  {return SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);}
double NQ_NormalizeLots(double raw)
  {
   double step=NQ_VolumeStep();
   if(step<=0.)return 0.;
   double floorVol=MathFloor(raw/step+1e-9)*step;
   // Support non-decimal volume increments, e.g. 0.25 lot steps.
   return NormalizeDouble(floorVol,8);
  }
int NQ_VolUnits(double volume)
  {double step=NQ_VolumeStep();return step>0.? (int)MathRound(volume/step):0;}
// Calculate actual contract/currency stop loss via MT5 for the configured FBS symbol.
// Include adverse slippage allowance in the sizing quote. This is NOT a guarantee:
// gaps, slippage beyond deviation and commissions may cause larger realized loss.
double NQ_StopLossMoney(const int side,const double lots,
                        const double worstEntry,const double stop)
  {
   double pnl=0.;
   ENUM_ORDER_TYPE orderType=(side>0?ORDER_TYPE_BUY:ORDER_TYPE_SELL);
   if(!OrderCalcProfit(orderType,_Symbol,lots,worstEntry,stop,pnl) ||
      !MathIsValidNumber(pnl) || pnl>=0.)
      return -1.;
   return -pnl;
  }

double NQ_LotsForStop(const int side,const double currentPrice,const double stop)
  {
   double minLot=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double maxLot=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   double step=NQ_VolumeStep();
   double equity=AccountInfoDouble(ACCOUNT_EQUITY);
   double riskMoney=equity*NQ_ActiveRiskPct()/100.;
   if(minLot<=0. || maxLot<minLot || step<=0. || riskMoney<=0.)
     {if(InpShowDiagnostics)Print("NQ12: invalid symbol volume/equity specs; no order.");return 0.;}
   if(MathMin(maxLot,InpMaxLot)<minLot-1e-9)
     {if(InpShowDiagnostics)Print("NQ12: configured/broker max lot is below broker minimum; no order.");return 0.;}

   // Worst quoted fill within requested deviation; broker may slip further.
   double adverse=InpSlippageBrokerPoints*_Point;
   double worstEntry=currentPrice+side*adverse;
   double minLotLoss=NQ_StopLossMoney(side,minLot,worstEntry,stop);
   if(minLotLoss<=0.)
     {if(InpShowDiagnostics)Print("NQ12: OrderCalcProfit failed; no order.");return 0.;}

   double riskSized=minLot*riskMoney/minLotLoss;
   double raw=(InpFixedLots>0.?MathMin(InpFixedLots,riskSized):riskSized);
   bool forcedMin=false;

   // Explicit user opt-in: allow the broker minimum even when its SL loss
   // exceeds the configured 10% risk target. The mandatory SL remains active.
   if(raw<minLot-1e-9)
     {
      if(!InpForceMinLotWhenRiskExceeded)
        {
         if(InpShowDiagnostics)
            Print("NQ12: MIN LOT BLOCKED BY RISK: min=",DoubleToString(minLot,4),
                  " estimated SL loss=",DoubleToString(minLotLoss,2),
                  " risk budget=",DoubleToString(riskMoney,2),
                  ". Force-minimum option is disabled.");
         return 0.;
        }
      raw=minLot;
      forcedMin=true;
     }

   raw=MathMin(raw,MathMin(maxLot,InpMaxLot));
   double norm=NQ_NormalizeLots(raw);
   if(norm<minLot-1e-9)
     {
      if(InpShowDiagnostics)Print("NQ12: normalized lot below broker minimum; no order.");
      return 0.;
     }

   double estimated=NQ_StopLossMoney(side,norm,worstEntry,stop);
   if(estimated<=0.)
     {if(InpShowDiagnostics)Print("NQ12: final stop-risk calculation failed; no order.");return 0.;}

   if(estimated>riskMoney+1e-7)
     {
      if(!forcedMin)
        {
         if(InpShowDiagnostics)Print("NQ12: final lot risk exceeded target; trade blocked. loss=",
                                     estimated," budget=",riskMoney);
         return 0.;
        }
      double actualPct=(equity>0.?100.*estimated/equity:0.);
      Print("NQ12 WARNING: FORCED BROKER MINIMUM LOT. Estimated SL loss=",
            DoubleToString(estimated,2)," exceeds 10% target budget=",
            DoubleToString(riskMoney,2),"; estimated equity risk=",
            DoubleToString(actualPct,2),"%. Mandatory SL remains; losses can be larger.");
     }
   return norm;
  }

bool NQ_UseSingleExit(const double lots)
  {
   // Original thirds need at least three independently closable broker-minimum lots.
   double minLot=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double third=NQ_NormalizeLots(lots/3.);
   return third<minLot-1e-9;
  }

double NQ_SnapProfitTarget(const int side,const double theoretical)
  {
   double tick=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   if(tick<=0.)return 0.;
   // Round toward the entry; avoid implying more reward than the target.
   double units=theoretical/tick;
   double rounded=(side>0?MathFloor(units+1e-9):MathCeil(units-1e-9));
   return NormalizeDouble(rounded*tick,_Digits);
  }

bool NQ_PartialClose(const long ticket,const double lots)
  {
   if(!PositionSelectByTicket((ulong)ticket))return false;
   double v=PositionGetDouble(POSITION_VOLUME);
   double volume=NQ_NormalizeLots(MathMin(lots,v));
   if(volume<SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN)-1e-9)return false;
   bool buy=PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY;
   MqlTradeRequest req={};MqlTradeResult result={};
   MqlTick tick={};if(!SymbolInfoTick(_Symbol,tick))return false;
   req.action=TRADE_ACTION_DEAL;
   req.symbol=_Symbol;
   req.position=(ulong)ticket;
   req.magic=STRATEGY_MAGIC;
   req.type=(buy?ORDER_TYPE_SELL:ORDER_TYPE_BUY);
   req.volume=volume;
   req.price=(buy?tick.bid:tick.ask);
   req.deviation=(ulong)InpSlippageBrokerPoints;
   long fill=SymbolInfoInteger(_Symbol,SYMBOL_FILLING_MODE);
   if((fill&SYMBOL_FILLING_IOC)!=0)req.type_filling=ORDER_FILLING_IOC;
   else if((fill&SYMBOL_FILLING_FOK)!=0)req.type_filling=ORDER_FILLING_FOK;
   else req.type_filling=ORDER_FILLING_RETURN;
   bool ok=OrderSend(req,result);
   bool accepted=(ok && (result.retcode==TRADE_RETCODE_DONE || result.retcode==TRADE_RETCODE_DONE_PARTIAL));
   if(!accepted)Print("NQ12: partial close failed retcode=",result.retcode," order volume=",volume);
   return accepted;
  }
void NQ_CloseRemaining(const long ticket)
  {
   if(!PositionSelectByTicket((ulong)ticket))return;
   double remain=PositionGetDouble(POSITION_VOLUME);
   if(NQ_PartialClose(ticket,remain))NQ_Reset();
  }

void NQ_ManagePosition()
  {
   long id=NQ_FindPosition();
   if(id==0)
     {
      if(nqPositionTicket>0)NQ_Reset();
      return;
     }
   nqPositionTicket=id;
   if(nqRisk<=0.)NQ_Restore();
   if(!PositionSelectByTicket((ulong)id)||nqRisk<=0.)return;
   MqlTick tick={};if(!SymbolInfoTick(_Symbol,tick))return;
   int side=PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY?1:-1;
   double executable=(side>0?tick.bid:tick.ask);
   double move=side*(executable-nqEntry);
   double step=NQ_VolumeStep();
   if(nqTpStage==-2)
      return; // Unknown pre-migration partial stage: preserve broker SL, do not guess.
   if(nqTpStage==-1)
     {
      // Single micro-lot position: broker TP already sent; manage it on ticks too.
      if(move>=InpSmallVolumeTP_R*nqRisk-1e-9)
        {NQ_CloseRemaining(id);return;}
      if(nqBarsHeld>=RUNNER_MINUTES/(PeriodSeconds(STRATEGY_TF)/60))
        NQ_CloseRemaining(id);
      return;
     }
   int initialUnits=NQ_VolUnits(nqInitialVolume);
   if(initialUnits<3)return;
   int partUnits=initialUnits/3;
   int secondUnits=initialUnits/3;
   double v1=NQ_NormalizeLots(partUnits*step);
   double v2=NQ_NormalizeLots(secondUnits*step);
   if(nqTpStage==0 && move>=nqRisk)
     {
      if(NQ_PartialClose(id,v1)) {nqTpStage=1;NQ_Save();}
     }
   if(nqTpStage==1 && move>=1.5*nqRisk)
     {
      if(NQ_PartialClose(id,v2)) {nqTpStage=2;NQ_Save();}
     }
   if(nqBarsHeld>=RUNNER_MINUTES/(PeriodSeconds(STRATEGY_TF)/60))
      NQ_CloseRemaining(id);
  }

bool NQ_HasOtherPositionOnSymbol()
  {
   for(int j=PositionsTotal()-1;j>=0;j--)
     {
      ulong ticket=PositionGetTicket(j);
      if(ticket==0 || !PositionSelectByTicket(ticket))continue;
      if(PositionGetString(POSITION_SYMBOL)==_Symbol &&
         (ulong)PositionGetInteger(POSITION_MAGIC)!=(ulong)STRATEGY_MAGIC)
        return true;
     }
   return false;
  }
string NQ_PortfolioKey(const string suffix)
  {
   return "NQPORT_"+IntegerToString((long)AccountInfoInteger(ACCOUNT_LOGIN))+"_"+
          _Symbol+"_"+suffix;
  }
bool NQ_AccountDailyBrake()
  {
   if(NQ_ActiveDailyBrakePct()==0.0)return true; // perda diaria desativada pelo usuario
   int day=NQ_UtcDay(TimeCurrent());
   string dayKey=NQ_PortfolioKey("UTC_DAY");
   string equityKey=NQ_PortfolioKey("EQUITY_START");
   if(!GlobalVariableCheck(dayKey) || !GlobalVariableCheck(equityKey) ||
      (int)GlobalVariableGet(dayKey)!=day)
     {
      GlobalVariableSet(dayKey,(double)day);
      GlobalVariableSet(equityKey,AccountInfoDouble(ACCOUNT_EQUITY));
     }
   double start=GlobalVariableGet(equityKey);
   double current=AccountInfoDouble(ACCOUNT_EQUITY);
   if(start<=0.)return false;
   if(current<=start*(1.0-NQ_ActiveDailyBrakePct()/100.0))
     {
      if(InpShowDiagnostics)
         Print("NQ portfolio: DAILY EQUITY BRAKE reached; NEW order blocked. start=",
               start," current=",current);
      return false;
     }
   return true;
  }
double NQ_SnapProtectiveStop(const int side,const double theoretical)
  {
   const double tickSize=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   if(tickSize<=0.)return 0.;
   // Round AWAY from entry. Risk sizing recalculated after snapping.
   const double units=theoretical/tickSize;
   const double adjusted=(side>0?MathFloor(units+1e-9):MathCeil(units-1e-9));
   return NormalizeDouble(adjusted*tickSize,_Digits);
  }
void NQ_TryOpen()
  {
   if(!nqConfigReady || !InpEnableOrders || nqN<WARM_BARS+5)return;
   if(NQ_FindPosition()!=0)
     {if(InpShowDiagnostics)Print("NQ12: own position open; no second entry.");return;}
   if(InpBlockOtherSymbolPositions && NQ_HasOtherPositionOnSymbol())
     {if(InpShowDiagnostics)Print("NQ12: other EA/manual position on XAUUSD; no new trade.");return;}
   if(!NQ_AccountDailyBrake())return;
   bool inTester=(bool)MQLInfoInteger(MQL_TESTER);
   bool real=AccountInfoInteger(ACCOUNT_TRADE_MODE)==ACCOUNT_TRADE_MODE_REAL;
   if(real && !inTester && !InpAllowReal)
     {Print("NQ12: blocked REAL account. Test in Strategy Tester/demo by default.");return;}
   int i=nqN-2;
   int side=0;double stop=0.,quality=0.;
   if(!NQ_EvaluateSignal(i,side,stop,quality))
     {
      if(InpShowDiagnostics)Print("NQ12: no eligible Hull21 signal on closed M20 candle ",
                                   TimeToString(nqRates[i].time,TIME_DATE|TIME_MINUTES));
      return;
     }
   if(STRATEGY_ID==3)
     {
   int day=NQ_UtcDay(nqRates[i].time);
   if(day==nqLastSignalUtcDay)return;
   // Source uses one SIGNAL per full UTC Asia session, not one executed fill.
   nqLastSignalUtcDay=day;
     }
   MqlTick tick={};if(!SymbolInfoTick(_Symbol,tick))return;
   if(InpMaxSpreadBrokerPoints>0 &&
      (tick.ask-tick.bid)/_Point>InpMaxSpreadBrokerPoints)
     {if(InpShowDiagnostics)Print("NQ12: spread filter blocked entry.");return;}
   double currentPrice=(side>0?tick.ask:tick.bid);
   // Broker tick size may be larger than SYMBOL_POINT (XAUUSD varies by broker).
   // Convert the SL to a valid protective tick first, then size at ACTUAL distance.
   double normalizedStop=NQ_SnapProtectiveStop(side,stop);
   if(normalizedStop<=0.)return;
   double stopDistance=side*(currentPrice-normalizedStop);
   if(stopDistance<=0.)return;
   double minDistance=(double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL)*_Point;
   double tickStep=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   if(stopDistance<=minDistance+tickStep*0.01)
     {if(InpShowDiagnostics)Print("NQ12: stop too close to current price for broker.");return;}
   double lots=NQ_LotsForStop(side,currentPrice,normalizedStop);
   if(lots<=0.)return;
   bool small=NQ_UseSingleExit(lots);
   if(small && !InpSmallVolumeSingleTP)
     {if(InpShowDiagnostics)Print("NQ12: less than 3 broker-min lots, fallback disabled.");return;}
   double target=0.;
   if(small)
     {
      // Place full close as a real broker-side TP (survives VPS disconnection).
      target=NQ_SnapProfitTarget(side,currentPrice+side*InpSmallVolumeTP_R*stopDistance);
      double tpDistance=side*(target-currentPrice);
      if(target<=0. || tpDistance<=minDistance+tickStep*0.01)
        {if(InpShowDiagnostics)Print("NQ12: single-exit TP too close for broker.");return;}
     }
   nqTrade.SetExpertMagicNumber(STRATEGY_MAGIC);
   nqTrade.SetDeviationInPoints(InpSlippageBrokerPoints);
   nqTrade.SetTypeFillingBySymbol(_Symbol);
   string comment=STRATEGY_LABEL;
   bool ok=(side>0?nqTrade.Buy(lots,_Symbol,0.,normalizedStop,target,comment):
                nqTrade.Sell(lots,_Symbol,0.,normalizedStop,target,comment));
   if(!ok || (nqTrade.ResultRetcode()!=TRADE_RETCODE_DONE &&
                nqTrade.ResultRetcode()!=TRADE_RETCODE_PLACED))
     {Print("NQ12 order rejected retcode=",nqTrade.ResultRetcode()," description=",nqTrade.ResultRetcodeDescription());return;}
   nqPositionTicket=NQ_FindPosition();
   if(nqPositionTicket<=0 || !PositionSelectByTicket((ulong)nqPositionTicket))
     {Print("NQ12: order placed but position retrieval failed; verify terminal.");return;}
   nqEntry=PositionGetDouble(POSITION_PRICE_OPEN);
   nqSide=side;nqRisk=side*(nqEntry-normalizedStop);
   nqInitialVolume=PositionGetDouble(POSITION_VOLUME);
   nqTpStage=(small?-1:0);nqBarsHeld=0;
   NQ_Save();
   if(InpShowDiagnostics)
      Print(STRATEGY_LABEL," opened ",side>0?"LONG":"SHORT"," volume=",nqInitialVolume,
             " entry=",nqEntry," SL=",normalizedStop,
             " TP=",target," mode=",small?"SINGLE 1.5R":"THIRDS + RUNNER",
             " ATR=",nqAtr[i]," quality=",quality);
  }

int OnInit()
  {
   // MT5 unloads EAs when OnInit() returns non-zero. Keep EA visible instead;
   // if a .set file is unsafe, disable trading and explain it in Experts log.
   nqConfigReady=true;
   if(StringFind(_Symbol,"XAUUSD")!=0)
     {
      nqConfigReady=false;
      Print("NQ12 v1.15: WRONG CHART SYMBOL: ",_Symbol,
            ". Attach to XAUUSD (including FBS suffix) to enable trades.");
     }
   if(PeriodSeconds(STRATEGY_TF)<=0)
     {
      nqConfigReady=false;
      Print("NQ12 v1.15: M20 timeframe not available; trading disabled.");
     }
   if(InpMaxDailyEquityLossPct<0. || !MathIsValidNumber(InpMaxDailyEquityLossPct) ||
      InpRiskPercent<=0. || InpMaxLot<=0. || InpFixedLots<0. ||
      InpSlippageBrokerPoints<0 || InpSmallVolumeTP_R<0.5 || InpSmallVolumeTP_R>10.)
     {
      nqConfigReady=false;
      Print("NQ12 v1.15: INVALID INPUTS: risk must be >0; max lot >0; ",
            "daily loss must be >=0 (0 disables); fixed lots >=0; slippage >=0; TP_R in [0.5,10]. ",
            "Expert stays attached but does NOT trade until inputs are corrected.");
     }
   if(InpRiskPercent>10.0)
      Print("NQ12 v1.15: risk requested=",DoubleToString(InpRiskPercent,2),
            "% capped to 10.00% of equity.");
   if(NQ_ActiveRiskPct()>=9.99)
      Print("NQ12 v1.14 WARNING: risk budget is 10% of equity per trade; this is very aggressive. ",
            "FORCE MIN LOT option=",InpForceMinLotWhenRiskExceeded," (actual risk may exceed the 10% target).");
   if(InpMaxDailyEquityLossPct==0.0)
      Print("NQ12 v1.15: limite de perda diaria DESATIVADO pelo usuario (0%).");
   else if(InpMaxDailyEquityLossPct>0.0)
      Print("NQ12 v1.15: limite de perda diaria configurado pelo usuario em ",
            DoubleToString(InpMaxDailyEquityLossPct,2),"%, sem teto automatico.");
   nqTrade.SetExpertMagicNumber(STRATEGY_MAGIC);
   nqTrade.SetTypeFillingBySymbol(_Symbol);
   NQ_Restore();
   Print("NQ12 v1.14 INIT: symbol=",_Symbol,
         " timeframe=M20 config_ready=",nqConfigReady,
         " REAL_ALLOWED=",InpAllowReal,
         " risk_effective_pct=",DoubleToString(NQ_ActiveRiskPct(),2),
         " daily_brake_configured_pct=",DoubleToString(NQ_ActiveDailyBrakePct(),2),
         " lot_cap=",DoubleToString(InpMaxLot,2),
         ". Forced minimum option=",InpForceMinLotWhenRiskExceeded,"; actual risk can exceed target when broker minimum is forced.");
   return INIT_SUCCEEDED;
  }
void OnDeinit(const int reason)
  {
   NQ_Save();
   Print("NQ12 v1.14 DEINIT reason=",reason,
         " (8=init failed, 1=removed, 2=recompiled, 5=parameters, 7=template)");
  }
void OnTick()
  {
   if(!nqConfigReady)return; // on invalid old presets, never issue trades or unexpected closes
   NQ_ManagePosition();
   datetime currentBar=iTime(_Symbol,STRATEGY_TF,0);
   if(currentBar==0 || currentBar==nqCurrentBar)return;
   nqCurrentBar=currentBar;
   if(NQ_FindPosition()!=0){nqBarsHeld++;NQ_Save();NQ_ManagePosition();}
   if(!NQ_LoadIndicators())return;
   NQ_TryOpen();
  }
