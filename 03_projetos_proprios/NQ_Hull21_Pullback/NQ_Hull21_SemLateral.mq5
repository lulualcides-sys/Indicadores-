//+------------------------------------------------------------------+
//| NQ12_Hull21_Pullback_Indicador.mq5                               |
//| Indicador visual com as MESMAS regras de entrada do EA           |
//| "03_Hull21_Pullback_M20_v1_15_ForcaLoteMinimo" (STRATEGY_ID 2).  |
//|                                                                  |
//| - Sinais SOMENTE em candles fechados (sem repaint).              |
//| - O sinal do candle i so e validado quando o candle i+1 abre,    |
//|   pois o EA usa a abertura de i+1 para checar o risco (0.12-3 ATR)|
//| - Use em grafico M20 para reproduzir o EA.                       |
//| RESEARCH ONLY - nao e recomendacao de investimento.              |
//+------------------------------------------------------------------+
#property copyright   "Nexus Quant - research translation"
#property version     "1.10"
#property description "v1.10: filtro de LATERALIZACAO por ADX (padrao 30). Hull21 Pullback (regras do EA NQ12 v1.15). Setas, Entrada/SL/TP, painel e alertas."
#property description "Sinais confirmados apenas em candles fechados - sem repaint. Use em M20."
#property indicator_chart_window
#property indicator_buffers 10
#property indicator_plots   4

#property indicator_label1  "Hull21"
#property indicator_type1   DRAW_COLOR_LINE
#property indicator_color1  clrLimeGreen,clrTomato
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

#property indicator_label2  "EMA55"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrGold
#property indicator_style2  STYLE_SOLID
#property indicator_width2  1

#property indicator_label3  "Sinal COMPRA"
#property indicator_type3   DRAW_ARROW
#property indicator_color3  clrLime
#property indicator_width3  2

#property indicator_label4  "Sinal VENDA"
#property indicator_type4   DRAW_ARROW
#property indicator_color4  clrRed
#property indicator_width4  2

//--- Regras identicas ao EA v1.15 (STRATEGY_ID==2). NAO alterar para manter fidelidade.
#define R_BODY_MIN      0.15        // |corpo|/(max-min) > 0.15
#define R_BUFFER_ATR    0.12        // SL = min(low,Hull) - 0.12*ATR (compra)
#define R_RISK_MIN_ATR  0.12        // risco inicial >= 0.12 ATR
#define R_RISK_MAX_ATR  3.00        // risco inicial <= 3.00 ATR
#define R_ATR_ALPHA     (1.0/14.0)  // ATR = EMA(TR, alpha 1/14)
#define R_EMA55_ALPHA   (2.0/56.0)  // EMA55
#define R_RUNNER_MIN    5760        // saida por tempo: 5760 minutos (288 candles M20)
#define R_PANEL_ROWS    12

enum ENUM_PANEL
  {
   PANEL_SIMPLE=0,   // Simples (limpo)
   PANEL_FULL=1      // Completo
  };
enum ENUM_NQ_EXIT
  {
   EXIT_SINGLE_TP=0, // TP unico (lote pequeno: <3 lotes minimos, igual ao EA)
   EXIT_THIRDS=1,    // Tercos: 1/3 em 1R, 1/3 em 1.5R, runner ate SL/tempo
   EXIT_TRAIL=2      // Stop que trava lucro + trailing (NAO existe no EA v1.15)
  };

input group "01 - Sinais"
input int          InpWarmBars        = 240;   // Candles de aquecimento (EA: 240)
input bool         InpOnePosition     = true;  // Simular 1 posicao por vez (como o EA)
input bool         InpShowBlocked     = false; // Mostrar sinais ignorados por posicao aberta

input int          InpADXMin          = 30;    // Filtro lateral: so entra com ADX(14) >= X (0 = desliga)

input group "02 - Saidas (iguais ao EA)"
input ENUM_NQ_EXIT InpExitMode       = EXIT_TRAIL; // Modo de saida
input double       InpTP_R            = 1.50;  // TP unico em R (InpSmallVolumeTP_R do EA)
input double       InpBE_R            = 1.00;  // Trailing: trava lucro quando lucro >= X R
input double       InpBELockR         = 0.30;  // Trailing: lucro minimo travado (R)
input double       InpLockPct         = 40.0;  // Trailing: trava no minimo X% do maior lucro (3000 pts -> 1200)
input double       InpTrailStartR     = 1.50;  // Trailing: segue o preco a partir de X R
input double       InpTrailATR        = 2.00;  // Trailing: distancia do stop em ATR

input group "03 - Desenho"
input bool         InpShowLevels      = true;  // Mostrar Entrada/SL/TP na hora da entrada
input bool         InpLevelsOnlyLast  = true;  // So o ultimo sinal (false = todos do historico)
input bool            InpKeepLevels      = false; // Manter Entrada/SL/TP depois que o trade fecha
input int          InpLevelBars       = 15;    // Comprimento das linhas (candles)
input int          InpLevelsLookback  = 2000;  // Desenhar linhas so nos ultimos N candles
input color        InpEntryColor      = clrSilver;
input color        InpSLColor         = clrRed;
input color        InpTPColor         = clrLime;
input color        InpTP1Color        = clrMediumSeaGreen;
input bool         InpShowPoints      = true;  // Mostrar pontos do trade junto da seta
input int          InpPointsFontSize  = 8;
input bool         InpShowExitDots    = true;  // Bolinha onde o trade saiu (TP/SL/tempo)
input bool         InpShowTradePath   = true;  // Linha ligando entrada -> saida
input bool         InpShowPanel       = true;  // Mostrar painel
input ENUM_PANEL   InpPanelStyle      = PANEL_SIMPLE; // Estilo do painel
input bool         InpPanelRight      = true;  // Painel no lado DIREITO do grafico
input int          InpPanelX          = 10;
input int          InpPanelY          = 25;
input int          InpFontSize        = 9;

input group "04 - Alertas (somente sinais novos confirmados)"
input bool         InpAlertPopup      = true;
input bool         InpAlertSound      = true;
input string       InpSoundFile       = "alert.wav";
input bool         InpAlertPush       = false; // Notificacao no celular (MetaQuotes ID)
input bool         InpAlertEmail      = false;

//--- buffers
double gHull[],gHullClr[],gEma[],gBuy[],gSell[],gAtr[],gDiff[],gPdm[],gMdm[],gAdx[];
int    gLateral=0;   // sinais bloqueados pelo filtro lateral

//--- estado
const string PFX="NQH21_";
int      gNextBar=0;          // proximo candle fechado a processar
int      gRunnerBars=288;
double   gTick=0.;
datetime gLastAlert=0;

//--- operacao simulada (para "1 posicao por vez", linhas e painel)
bool   gInTrade=false;
int    gSide=0,gEntryBar=-1,gStage=0,gTradeId=0;
double gEntry=0.,gSL=0.,gTP=0.,gTP1=0.,gTP2=0.,gDist=0.,gRealR=0.,gRemain=1.,gStop=0.,gBest=0.;
bool   gDrawn=false;
bool   gMarkTrade=false;   // desenhar pontos/bolinhas deste trade
int      gSigBar=-1;          // candle da seta do trade atual
double   gSigTextPrice=0.;    // preco do texto de pontos
double   gTotalPts=0.,gLastPts=0.;

//--- ultimo sinal / estatisticas
int      gLastSide=0;
datetime gLastSigTime=0;
double   gLastEntry=0.,gLastSL=0.,gLastTP=0.;
string   gLastResult="-";
int      gSignals=0,gBlocked=0,gWinTP=0,gLossSL=0,gTimeOut=0,gReplaced=0,gWins=0,gLosses=0;
double   gGrossW=0.,gGrossL=0.;
double   gSumR=0.;

//+------------------------------------------------------------------+
string Px(const double x){return DoubleToString(x,_Digits);}
string TName(const int id,const string s){return PFX+"T"+IntegerToString(id)+"_"+s;}

// Igual ao EA: compra arredonda para baixo, venda para cima (SL longe da entrada, TP perto).
double SnapPrice(const int side,const double price)
  {
   double units=price/gTick;
   double r=(side>0?MathFloor(units+1e-9):MathCeil(units-1e-9));
   return NormalizeDouble(r*gTick,_Digits);
  }

double WmaClose(const double &close[],const int i,const int len)
  {
   double total=0.,weights=0.;
   for(int k=0;k<len;k++)
     {
      double w=(double)(len-k);
      total+=close[i-k]*w;
      weights+=w;
     }
   return total/weights;
  }

//+------------------------------------------------------------------+
//| Regra de entrada - copia fiel de NQ_EvaluateSignal (ID 2)        |
//+------------------------------------------------------------------+
bool EvaluateSignal(const int i,const int rates_total,const double &open[],const double &high[],
                    const double &low[],const double &close[],int &side,double &stop)
  {
   side=0;stop=0.;
   if(i<InpWarmBars || i<25 || i+1>=rates_total || gAtr[i]<=0.)return false;
   double hull=gHull[i],old=gHull[i-1];
   if(hull==EMPTY_VALUE || old==EMPTY_VALUE)return false;
   double o=open[i],c=close[i],h=high[i],l=low[i],a=gAtr[i],slow=gEma[i];
   double body=(c-o)/MathMax(1e-8,h-l);
   if(hull>old && c>hull && l<hull && c>slow && body>R_BODY_MIN)side=1;
   else if(hull<old && c<hull && h>hull && c<slow && body<-R_BODY_MIN)side=-1;
   if(side==0)return false;
   if(InpADXMin>0 && gAdx[i]<InpADXMin){gLateral++;return false;}   // mercado lateral
   stop=(side>0?MathMin(l,hull)-R_BUFFER_ATR*a:MathMax(h,hull)+R_BUFFER_ATR*a);
   double risk=side*(open[i+1]-stop);           // risco medido na abertura do candle seguinte
   if(!(risk>=R_RISK_MIN_ATR*a && risk<=R_RISK_MAX_ATR*a))return false;
   return true;
  }

// Previa do candle em formacao (NAO confirmada). Usa o preco atual como entrada aproximada.
int PreviewSetup(const int i,const double &open[],const double &high[],const double &low[],const double &close[])
  {
   if(i<InpWarmBars || i<25 || gAtr[i]<=0. || gHull[i]==EMPTY_VALUE || gHull[i-1]==EMPTY_VALUE)return 0;
   double hull=gHull[i],old=gHull[i-1];
   double o=open[i],c=close[i],h=high[i],l=low[i],a=gAtr[i],slow=gEma[i];
   double body=(c-o)/MathMax(1e-8,h-l);
   int side=0;
   if(hull>old && c>hull && l<hull && c>slow && body>R_BODY_MIN)side=1;
   else if(hull<old && c<hull && h>hull && c<slow && body<-R_BODY_MIN)side=-1;
   if(side==0)return 0;
   if(InpADXMin>0 && gAdx[i]<InpADXMin)return 0;
   double stop=(side>0?MathMin(l,hull)-R_BUFFER_ATR*a:MathMax(h,hull)+R_BUFFER_ATR*a);
   double risk=side*(c-stop);
   if(!(risk>=R_RISK_MIN_ATR*a && risk<=R_RISK_MAX_ATR*a))return 0;
   return side;
  }

//+------------------------------------------------------------------+
//| Objetos                                                           |
//+------------------------------------------------------------------+
void SetSeg(const string name,const datetime t1,const double p,datetime t2,const color clr,
            const ENUM_LINE_STYLE st,const int w,const string tip)
  {
   if(t2<=t1)t2=t1+PeriodSeconds();
   if(ObjectFind(0,name)<0)
     {
      if(!ObjectCreate(0,name,OBJ_TREND,0,t1,p,t2,p))return;
      ObjectSetInteger(0,name,OBJPROP_RAY_RIGHT,false);
      ObjectSetInteger(0,name,OBJPROP_RAY_LEFT,false);
      ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
      ObjectSetInteger(0,name,OBJPROP_BACK,true);
     }
   else
     {
      ObjectMove(0,name,0,t1,p);
      ObjectMove(0,name,1,t2,p);
     }
   ObjectSetInteger(0,name,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,name,OBJPROP_STYLE,st);
   ObjectSetInteger(0,name,OBJPROP_WIDTH,w);
   ObjectSetString(0,name,OBJPROP_TOOLTIP,tip);
  }

void MoveSegEnd(const string name,datetime t2)
  {
   if(ObjectFind(0,name)<0)return;
   datetime t1=(datetime)ObjectGetInteger(0,name,OBJPROP_TIME,0);
   if(t2<=t1)t2=t1+PeriodSeconds();
   double p=ObjectGetDouble(0,name,OBJPROP_PRICE,1);
   ObjectMove(0,name,1,t2,p);
  }


//+------------------------------------------------------------------+
//| Niveis Entrada/SL/TP desenhados NA HORA DA ENTRADA                |
//| Linhas finas e curtas. Rotulo da entrada no INICIO da linha e     |
//| SL/TP no FIM, acima ou abaixo da linha -> nao se sobrepoem.       |
//+------------------------------------------------------------------+
string LvlName(const int id,const string tag){return PFX+"L"+IntegerToString(id)+"_"+tag;}
void LvlLine(const int id,const string tag,const datetime t1,const double p,const color clr,
             const ENUM_LINE_STYLE st,const string label,const bool labelAtStart,const bool above)
  {
   datetime t2=t1+InpLevelBars*PeriodSeconds();
   string n=LvlName(id,tag);
   if(ObjectFind(0,n)<0)
     {
      if(!ObjectCreate(0,n,OBJ_TREND,0,t1,p,t2,p))return;
      ObjectSetInteger(0,n,OBJPROP_RAY_RIGHT,false);
      ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
     }
   else {ObjectMove(0,n,0,t1,p);ObjectMove(0,n,1,t2,p);}
   ObjectSetInteger(0,n,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,n,OBJPROP_STYLE,st);
   ObjectSetInteger(0,n,OBJPROP_WIDTH,1);
   ObjectSetString(0,n,OBJPROP_TOOLTIP,label);
   string tn=n+"_T";
   datetime tl=(labelAtStart?t1:t2);
   if(ObjectFind(0,tn)<0)
     {
      if(!ObjectCreate(0,tn,OBJ_TEXT,0,tl,p))return;
      ObjectSetString(0,tn,OBJPROP_FONT,"Segoe UI Semibold");
      ObjectSetInteger(0,tn,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,tn,OBJPROP_HIDDEN,true);
     }
   else ObjectMove(0,tn,0,tl,p);
   ObjectSetInteger(0,tn,OBJPROP_ANCHOR,above?ANCHOR_LEFT_LOWER:ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0,tn,OBJPROP_FONTSIZE,InpPointsFontSize);
   ObjectSetInteger(0,tn,OBJPROP_COLOR,clr);
   ObjectSetString(0,tn,OBJPROP_TEXT,label);
  }
string LvlPts(const double from,const double to,const int side)
  {double p=side*(to-from)/_Point;return (p>=0.?"+":"")+DoubleToString(p,0);}
void DrawEntryLevels(const int id,const datetime t1,const int side,const double entry,const double sl,
                     const double tp,const double tp1,const double tp2,const double be)
  {
   if(InpLevelsOnlyLast && id>1)ObjectsDeleteAll(0,PFX+"L"+IntegerToString(id-1)+"_");
   string sd=(side>0?"COMPRA ":"VENDA ");
   LvlLine(id,"E",t1,entry,InpEntryColor,STYLE_SOLID,sd+Px(entry),true,true);
   LvlLine(id,"SL",t1,sl,InpSLColor,STYLE_SOLID,"SL "+Px(sl)+"  "+LvlPts(entry,sl,side),false,sl>entry);
   if(tp>0.) LvlLine(id,"TP",t1,tp,InpTPColor,STYLE_SOLID,"TP "+Px(tp)+"  "+LvlPts(entry,tp,side),false,tp>entry);
   if(tp1>0.)LvlLine(id,"TP1",t1,tp1,InpTPColor,STYLE_DOT,"TP1 "+Px(tp1),false,tp1>entry);
   if(tp2>0.)LvlLine(id,"TP2",t1,tp2,InpTPColor,STYLE_SOLID,"TP2 "+Px(tp2)+"  "+LvlPts(entry,tp2,side),false,tp2>entry);
   if(be>0.) LvlLine(id,"BE",t1,be,C'90,140,110',STYLE_DOT,"1R "+Px(be),false,be>entry);
  }
// Trailing: move a linha de SL do trade atual para o stop novo
void MoveStopLevel(const int id,const double entry,const double stop,const int side)
  {
   string n=LvlName(id,"SL");
   if(ObjectFind(0,n)<0)return;
   datetime t1=(datetime)ObjectGetInteger(0,n,OBJPROP_TIME,0);
   bool profit=(side*(stop-entry)>=0.);
   LvlLine(id,"SL",t1,stop,profit?clrGold:InpSLColor,STYLE_SOLID,
           "STOP "+Px(stop)+"  "+LvlPts(entry,stop,side),false,stop>=entry);
  }

void DrawTradeLevels(const datetime t1,const datetime t2)
  {
   string s=(gSide>0?"COMPRA":"VENDA");
   SetSeg(TName(gTradeId,"E"),t1,gEntry,t2,InpEntryColor,STYLE_SOLID,1,s+" entrada "+Px(gEntry));
   SetSeg(TName(gTradeId,"SL"),t1,gSL,t2,InpSLColor,STYLE_SOLID,2,s+" SL "+Px(gSL));
   if(InpExitMode==EXIT_SINGLE_TP)
      SetSeg(TName(gTradeId,"TP"),t1,gTP,t2,InpTPColor,STYLE_SOLID,2,
             s+" TP "+DoubleToString(InpTP_R,2)+"R "+Px(gTP));
   else
     {
      SetSeg(TName(gTradeId,"TP1"),t1,gTP1,t2,InpTP1Color,STYLE_DOT,1,s+" TP1 1R (fecha 1/3) "+Px(gTP1));
      SetSeg(TName(gTradeId,"TP2"),t1,gTP2,t2,InpTPColor,STYLE_DASH,1,s+" TP2 1.5R (fecha 1/3) "+Px(gTP2));
     }
  }

void ExtendTradeLevels(const datetime t2)
  {
   MoveSegEnd(TName(gTradeId,"E"),t2);
   MoveSegEnd(TName(gTradeId,"SL"),t2);
   MoveSegEnd(TName(gTradeId,"TP"),t2);
   MoveSegEnd(TName(gTradeId,"TP1"),t2);
   MoveSegEnd(TName(gTradeId,"TP2"),t2);
  }

void DrawBlocked(const int k,const datetime t,const double price)
  {
   string n=PFX+"B"+IntegerToString(k);
   if(ObjectFind(0,n)>=0)return;
   if(!ObjectCreate(0,n,OBJ_ARROW,0,t,price))return;
   ObjectSetInteger(0,n,OBJPROP_ARROWCODE,159);
   ObjectSetInteger(0,n,OBJPROP_COLOR,clrGray);
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
   ObjectSetString(0,n,OBJPROP_TOOLTIP,"Sinal ignorado: EA ja estaria posicionado");
  }

string PtsTxt(const double pts){return (pts>=0.?"+":"")+DoubleToString(pts,0)+" pts";}

// Texto de pontos junto da seta (compra: abaixo da seta; venda: acima da seta, fora do candle)
void SetPointsText(const datetime t,const double price,const int side,const string txt,const color clr)
  {
   if(!InpShowPoints)return;
   string n=TName(gTradeId,"PTS");
   if(ObjectFind(0,n)<0)
     {
      if(!ObjectCreate(0,n,OBJ_TEXT,0,t,price))return;
      ObjectSetString(0,n,OBJPROP_FONT,"Arial Bold");
      ObjectSetInteger(0,n,OBJPROP_ANCHOR,side>0?ANCHOR_UPPER:ANCHOR_LOWER);
      ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
     }
   ObjectSetInteger(0,n,OBJPROP_FONTSIZE,InpPointsFontSize);
   ObjectSetString(0,n,OBJPROP_TEXT,txt);
   ObjectSetInteger(0,n,OBJPROP_COLOR,clr);
  }

//+------------------------------------------------------------------+
//| Operacao simulada                                                 |
//+------------------------------------------------------------------+
void DrawDot(const string name,const datetime t,const double price,const color clr,const string tip)
  {
   if(!InpShowExitDots || !gMarkTrade)return;
   if(ObjectFind(0,name)<0 && !ObjectCreate(0,name,OBJ_ARROW,0,t,price))return;
   ObjectMove(0,name,0,t,price);
   ObjectSetInteger(0,name,OBJPROP_ARROWCODE,159);   // bolinha pequena
   ObjectSetInteger(0,name,OBJPROP_ANCHOR,ANCHOR_CENTER);
   ObjectSetInteger(0,name,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,name,OBJPROP_WIDTH,2);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
   ObjectSetString(0,name,OBJPROP_TOOLTIP,tip+" "+Px(price));
  }


// Linha pontilhada ligando a ENTRADA a SAIDA de cada trade (igual historico do MT5)
string WhyTxt(const string why)
  {
   if(why=="TRAIL")return "TRAVA";
   if(why=="SUBST")return "TROCA";
   return why;
  }
void DrawTradePath(const string name,const datetime t1,const double p1,datetime t2,const double p2,
                   const color clr,const string tip)
  {
   if(!InpShowTradePath)return;
   if(t2<=t1)t2=t1+PeriodSeconds()/2;
   if(ObjectFind(0,name)<0)
     {
      if(!ObjectCreate(0,name,OBJ_TREND,0,t1,p1,t2,p2))return;
      ObjectSetInteger(0,name,OBJPROP_RAY_RIGHT,false);
      ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
      ObjectSetInteger(0,name,OBJPROP_BACK,true);
     }
   else {ObjectMove(0,name,0,t1,p1);ObjectMove(0,name,1,t2,p2);}
   ObjectSetInteger(0,name,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,name,OBJPROP_STYLE,STYLE_DOT);
   ObjectSetInteger(0,name,OBJPROP_WIDTH,1);
   ObjectSetString(0,name,OBJPROP_TOOLTIP,tip);
  }

void CloseTrade(const int k,const datetime &time[],const string why,const double totalR,const double exitPrice)
  {
   double ptsTip=totalR*gDist/_Point;
   string tip=(gSide>0?"COMPRA":"VENDA")+" | entrada "+Px(gEntry)+" | saida "+Px(exitPrice)+
              " ("+WhyTxt(why)+") | "+PtsTxt(ptsTip);
   DrawDot(TName(gTradeId,"X"),time[k],exitPrice,
           why=="TEMPO"?clrGold:(ptsTip>=0.?clrLime:clrRed),tip);
   if(gMarkTrade)DrawTradePath(TName(gTradeId,"PATH"),time[gEntryBar],gEntry,time[k],exitPrice,
                               ptsTip>=0.?clrLime:clrRed,tip);
   if(why=="TP")gWinTP++;
   else if(why=="SL")gLossSL++;
   else if(why=="TEMPO")gTimeOut++;
   else gReplaced++;
   gSumR+=totalR;
   double pts=totalR*gDist/_Point;
   gTotalPts+=pts;gLastPts=pts;
   if(pts>0.){gWins++;gGrossW+=pts;}
   else if(pts<0.){gLosses++;gGrossL+=-pts;}
   if(gSigBar>=0 && ObjectFind(0,TName(gTradeId,"PTS"))>=0)
     {
      SetPointsText(time[gSigBar],gSigTextPrice,gSide,PtsTxt(pts),pts>=0.?clrLime:clrRed);
      ObjectSetString(0,TName(gTradeId,"PTS"),OBJPROP_TOOLTIP,tip);
     }
   gLastResult=why+" "+PtsTxt(pts)+" ("+(totalR>=0.?"+":"")+DoubleToString(totalR,2)+"R)";
   if(gDrawn)ExtendTradeLevels(time[k]);
   // Trade encerrado: some com Entrada/SL/TP (ficam so a bolinha e os pontos)
   if(InpShowLevels && !InpKeepLevels)ObjectsDeleteAll(0,PFX+"L"+IntegerToString(gTradeId)+"_");
   gInTrade=false;gDrawn=false;
  }

// Avalia o candle fechado k contra a operacao aberta (SL testado antes do TP: conservador).
void ManageTrade(const int k,const datetime &time[],const double &high[],const double &low[],const double &close[])
  {
   if(!gInTrade || k<gEntryBar || gDist<=0.)return;
   string why="";
   double exitR=0.,exitPx=0.;
   bool slHit=(gSide>0?low[k]<=gStop:high[k]>=gStop);
   if(slHit)
     {
      why=(MathAbs(gStop-gSL)<gTick*0.5?"SL":"TRAIL");
      exitR=gSide*(gStop-gEntry)/gDist;exitPx=gStop;
     }
   else
     {
      if(InpExitMode==EXIT_SINGLE_TP)
        {
         if(gSide>0?high[k]>=gTP:low[k]<=gTP)
           {why="TP";exitR=gSide*(gTP-gEntry)/gDist;exitPx=gTP;}
        }
      else if(InpExitMode==EXIT_THIRDS)
        {
         if(gStage==0 && (gSide>0?high[k]>=gTP1:low[k]<=gTP1))
           {gStage=1;gRealR+=1.0/3.0;gRemain-=1.0/3.0;DrawDot(TName(gTradeId,"TP1"+"D"),time[k],gTP1,clrMediumSeaGreen,"TP1 1R");}
         if(gStage==1 && (gSide>0?high[k]>=gTP2:low[k]<=gTP2))
           {gStage=2;gRealR+=1.5/3.0;gRemain-=1.0/3.0;DrawDot(TName(gTradeId,"TP2"+"D"),time[k],gTP2,clrLime,"TP2 1.5R");}
        }
      if(why=="" && k-gEntryBar+1>=gRunnerBars)
        {why="TEMPO";exitR=gSide*(close[k]-gEntry)/gDist;exitPx=close[k];}
     }
   if(why!=""){CloseTrade(k,time,why,gRealR+gRemain*exitR,exitPx);return;}
   //--- trailing: atualiza o stop para o PROXIMO candle (so anda a favor)
   if(InpExitMode==EXIT_TRAIL)
     {
      gBest=(gSide>0?MathMax(gBest,high[k]):MathMin(gBest,low[k]));
      double fav=gSide*(gBest-gEntry);
      double ns=gStop;
      if(fav>=InpBE_R*gDist)
        {
         // trava = o maior entre 0.3R e X% do maior lucro ja atingido
         double lockPx=MathMax(InpBELockR*gDist,InpLockPct/100.0*fav);
         lockPx=MathMax(lockPx,gTick);
         double be=gEntry+gSide*lockPx;
         ns=(gSide>0?MathMax(ns,be):MathMin(ns,be));
        }
      if(fav>=InpTrailStartR*gDist)
        {
         double t=gBest-gSide*InpTrailATR*gAtr[k];
         ns=(gSide>0?MathMax(ns,t):MathMin(ns,t));
        }
      ns=SnapPrice(gSide,ns);
      if(gSide>0?ns>gStop:ns<gStop)
        {
         gStop=ns;
         if(InpShowLevels)MoveStopLevel(gTradeId,gEntry,gStop,gSide);
        }
     }
  }


// Checagem AO VIVO no candle em formacao: se o preco ja tocou o stop/alvo,
// o trade e encerrado na hora (um toque nao "desacontece", entao nao ha repaint).
void LiveExitCheck(const int last,const datetime &time[],const double &high[],const double &low[])
  {
   if(!gInTrade || last<gEntryBar || gDist<=0.)return;
   if(gSide>0?low[last]<=gStop:high[last]>=gStop)
     {
      string why=(MathAbs(gStop-gSL)<gTick*0.5?"SL":"TRAIL");
      CloseTrade(last,time,why,gRealR+gRemain*gSide*(gStop-gEntry)/gDist,gStop);
      return;
     }
   if(InpExitMode==EXIT_SINGLE_TP && (gSide>0?high[last]>=gTP:low[last]<=gTP))
      CloseTrade(last,time,"TP",gRealR+gRemain*gSide*(gTP-gEntry)/gDist,gTP);
  }

bool OpenTrade(const int k,const int side,const double rawStop,const int rates_total,
               const datetime &time[],const double &open[])
  {
   double entry=open[k+1];
   double sl=SnapPrice(side,rawStop);
   double dist=side*(entry-sl);
   if(sl<=0. || dist<=0.)return false;
   double tp=SnapPrice(side,entry+side*InpTP_R*dist);
   if(side*(tp-entry)<=0.)return false;
   gTradeId++;
   gInTrade=true;gSide=side;gEntryBar=k+1;gStage=0;
   gEntry=entry;gSL=sl;gDist=dist;gTP=tp;gStop=sl;gBest=entry;
   gTP1=entry+side*dist;
   gTP2=entry+side*1.5*dist;
   gRealR=0.;gRemain=1.;
   gMarkTrade=(k>=rates_total-InpLevelsLookback);
   gDrawn=false;
   if(InpShowLevels && gMarkTrade)
      DrawEntryLevels(gTradeId,time[k+1],side,gEntry,gSL,
                      InpExitMode==EXIT_SINGLE_TP?gTP:0.,
                      InpExitMode==EXIT_THIRDS?gTP1:0.,InpExitMode==EXIT_THIRDS?gTP2:0.,
                      InpExitMode==EXIT_TRAIL?gEntry+side*InpBE_R*gDist:0.);
   return true;
  }

//+------------------------------------------------------------------+
void FireAlert(const int side,const datetime barTime)
  {
   if(barTime==gLastAlert)return;
   gLastAlert=barTime;
   string tp=(InpExitMode==EXIT_SINGLE_TP?"TP "+Px(gTP):(InpExitMode==EXIT_THIRDS?"TP1 "+Px(gTP1)+" TP2 "+Px(gTP2):"alvo: trailing"));
   string msg="NQ12 Hull21: "+(side>0?"COMPRA":"VENDA")+" "+_Symbol+" "+EnumToString((ENUM_TIMEFRAMES)_Period)+
              " | entrada~"+Px(gEntry)+" SL "+Px(gSL)+" "+tp;
   if(InpAlertPopup)Alert(msg);
   else Print(msg);
   if(InpAlertSound)PlaySound(InpSoundFile);
   if(InpAlertPush)SendNotification(msg);
   if(InpAlertEmail)SendMail("NQ12 Hull21 sinal",msg);
  }

//+------------------------------------------------------------------+
//| Painel                                                            |
//+------------------------------------------------------------------+
int PanelWidth(){return (int)(InpFontSize*54);}

void PanelText(const int row,const string txt,const color clr)
  {
   string n=PFX+"P"+IntegerToString(row);
   if(ObjectFind(0,n)<0)
     {
      ObjectCreate(0,n,OBJ_LABEL,0,0,0);
      ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_UPPER);
      ObjectSetInteger(0,n,OBJPROP_ANCHOR,ANCHOR_LEFT_UPPER);
      ObjectSetString(0,n,OBJPROP_FONT,"Consolas");
      ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
      ObjectSetInteger(0,n,OBJPROP_BACK,false);
     }
   ObjectSetInteger(0,n,OBJPROP_CORNER,InpPanelRight?CORNER_RIGHT_UPPER:CORNER_LEFT_UPPER);
   ObjectSetInteger(0,n,OBJPROP_FONTSIZE,InpFontSize);
   // No canto direito a distancia X e medida da borda direita ate o inicio do texto
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,InpPanelRight?InpPanelX+PanelWidth()-8:InpPanelX+8);
   ObjectSetInteger(0,n,OBJPROP_YDISTANCE,InpPanelY+6+row*(InpFontSize+8));
   ObjectSetString(0,n,OBJPROP_TEXT,txt);
   ObjectSetInteger(0,n,OBJPROP_COLOR,clr);
  }

void PanelBackground()
  {
   string n=PFX+"PBG";
   if(ObjectFind(0,n)<0)
     {
      ObjectCreate(0,n,OBJ_RECTANGLE_LABEL,0,0,0);
      ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_UPPER);
      ObjectSetInteger(0,n,OBJPROP_BGCOLOR,C'18,20,28');
      ObjectSetInteger(0,n,OBJPROP_BORDER_TYPE,BORDER_FLAT);
      ObjectSetInteger(0,n,OBJPROP_COLOR,clrDimGray);
      ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
      ObjectSetInteger(0,n,OBJPROP_BACK,false);
     }
   // O retangulo e sempre ancorado no canto superior esquerdo dele mesmo;
   // no canto direito, X precisa incluir a largura do painel.
   ObjectSetInteger(0,n,OBJPROP_CORNER,InpPanelRight?CORNER_RIGHT_UPPER:CORNER_LEFT_UPPER);
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,InpPanelRight?InpPanelX+PanelWidth():InpPanelX);
   ObjectSetInteger(0,n,OBJPROP_YDISTANCE,InpPanelY);
   ObjectSetInteger(0,n,OBJPROP_XSIZE,PanelWidth());
   ObjectSetInteger(0,n,OBJPROP_YSIZE,R_PANEL_ROWS*(InpFontSize+8)+12);
  }


//+------------------------------------------------------------------+
//| Painel SIMPLES (mesmo visual do NQ PRO)                           |
//+------------------------------------------------------------------+
#define SP_W 240
void SpLabel(const string id,const int x,const int y,const string txt,const color clr,
             const int fs,const string font)
  {
   string n=PFX+"S"+id;
   if(ObjectFind(0,n)<0)
     {
      ObjectCreate(0,n,OBJ_LABEL,0,0,0);
      ObjectSetInteger(0,n,OBJPROP_ANCHOR,ANCHOR_LEFT_UPPER);
      ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
     }
   ObjectSetInteger(0,n,OBJPROP_CORNER,InpPanelRight?CORNER_RIGHT_UPPER:CORNER_LEFT_UPPER);
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,InpPanelRight?InpPanelX+SP_W-x:InpPanelX+x);
   ObjectSetInteger(0,n,OBJPROP_YDISTANCE,InpPanelY+y);
   ObjectSetString(0,n,OBJPROP_FONT,font);
   ObjectSetInteger(0,n,OBJPROP_FONTSIZE,fs);
   ObjectSetString(0,n,OBJPROP_TEXT,txt);
   ObjectSetInteger(0,n,OBJPROP_COLOR,clr);
  }
void SpRect(const string id,const int x,const int y,const int w,const int h,const color bg)
  {
   string n=PFX+"S"+id;
   if(ObjectFind(0,n)<0)
     {
      ObjectCreate(0,n,OBJ_RECTANGLE_LABEL,0,0,0);
      ObjectSetInteger(0,n,OBJPROP_BORDER_TYPE,BORDER_FLAT);
      ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
     }
   ObjectSetInteger(0,n,OBJPROP_CORNER,InpPanelRight?CORNER_RIGHT_UPPER:CORNER_LEFT_UPPER);
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,InpPanelRight?InpPanelX+SP_W-x:InpPanelX+x);
   ObjectSetInteger(0,n,OBJPROP_YDISTANCE,InpPanelY+y);
   ObjectSetInteger(0,n,OBJPROP_XSIZE,w);
   ObjectSetInteger(0,n,OBJPROP_YSIZE,h);
   ObjectSetInteger(0,n,OBJPROP_BGCOLOR,bg);
   ObjectSetInteger(0,n,OBJPROP_COLOR,bg);
  }
void SpRow(const int r,const int y,const string key,const string val,const color vc)
  {
   SpLabel("K"+IntegerToString(r),16,y,key,C'125,130,150',InpFontSize,"Segoe UI");
   SpLabel("V"+IntegerToString(r),100,y,val,vc,InpFontSize,"Segoe UI Semibold");
  }

void UpdatePanelSimple(const int rates_total,const datetime &time[],const double &open[],
                       const double &high[],const double &low[],const double &close[])
  {
   int last=rates_total-1,k=rates_total-2;
   if(k<25)return;
   int rh=InpFontSize+10;
   int h=58+9*rh;
   color green=C'80,210,120',red=C'235,90,90',gray=C'125,130,150',white=C'230,232,240';

   SpRect("BG",0,0,SP_W,h,C'22,24,32');
   SpRect("ACC",0,0,3,h,gInTrade?(gSide>0?green:red):C'60,64,80');
   SpLabel("H1",16,9,"NQ HULL21",white,InpFontSize+3,"Segoe UI Semibold");
   SpLabel("H2",112,13,_Symbol+"  "+StringSubstr(EnumToString((ENUM_TIMEFRAMES)_Period),7),gray,InpFontSize-1,"Segoe UI");
   SpRect("SEP1",16,36,SP_W-32,1,C'50,54,70');

   bool hullUp=(gHull[k]>gHull[k-1]);
   bool up=(hullUp && close[k]>gEma[k]),dn=(!hullUp && close[k]<gEma[k]);
   bool lat=(InpADXMin>0 && gAdx[k]<InpADXMin);
   int y=44;
   string adxs="  ADX "+IntegerToString((int)MathRound(gAdx[k]));
   if(lat)SpRow(0,y,"Tendencia","LATERAL - sem entrada"+adxs,C'220,180,80');
   else   SpRow(0,y,"Tendencia",(up?"ALTA":(dn?"BAIXA":"LATERAL"))+adxs,up?green:(dn?red:C'220,180,80'));
   y+=rh;
   if(gInTrade && gLastSide!=0)
     {
      SpRow(1,y,"Sinal",(gLastSide>0?"COMPRA   ":"VENDA   ")+TimeToString(gLastSigTime,TIME_MINUTES),
            gLastSide>0?green:red);y+=rh;
      SpRow(2,y,"Entrada",Px(gLastEntry),white);y+=rh;
      bool moved=(gInTrade && MathAbs(gStop-gSL)>=gTick*0.5);
      SpRow(3,y,"Stop",Px(gInTrade?gStop:gLastSL)+(moved?"  (lucro travado)":""),moved?C'230,190,70':red);y+=rh;
      string alvo=(InpExitMode==EXIT_TRAIL?"trailing":InpExitMode==EXIT_SINGLE_TP?Px(gLastTP):
                   Px(gLastEntry+gLastSide*MathAbs(gLastEntry-gLastSL))+" / "+
                   Px(gLastEntry+gLastSide*1.5*MathAbs(gLastEntry-gLastSL)));
      SpRow(4,y,"Alvo",alvo,InpExitMode==EXIT_TRAIL?gray:green);y+=rh;
     }
   else
     {
      SpRow(1,y,"Sinal","aguardando o proximo",gray);y+=rh;
      SpRow(2,y,"Entrada","-",gray);y+=rh;
      SpRow(3,y,"Stop","-",gray);y+=rh;
      SpRow(4,y,"Alvo","-",gray);y+=rh;
     }
   if(gInTrade)
     {
      double pts=gSide*(close[last]-gEntry)/_Point;
      SpRow(5,y,"Agora",PtsTxt(pts),pts>=0.?green:red);
     }
   else if(gLastSide!=0)
      SpRow(5,y,"Ultimo trade",(gLastSide>0?"COMPRA ":"VENDA ")+TimeToString(gLastSigTime,TIME_MINUTES)+
            "   "+PtsTxt(gLastPts),gLastPts>=0.?green:red);
   else SpRow(5,y,"Ultimo trade","-",gray);
   y+=rh;
   SpRect("SEP2",16,y+2,SP_W-32,1,C'50,54,70');y+=10;
   SpRow(6,y,"Pontos",PtsTxt(gTotalPts),gTotalPts>=0.?green:red);y+=rh;
   int c=gWins+gLosses;
   string pf=(gGrossL>0.?DoubleToString(gGrossW/gGrossL,2):(gGrossW>0.?"inf":"-"));
   SpRow(7,y,"PF / acerto",pf+"   |   "+DoubleToString(c>0?100.*gWins/c:0.,0)+"%",gray);y+=rh;
   long secs=(long)(time[last]+PeriodSeconds()-TimeCurrent());
   if(secs<0)secs=0;
   int pv=PreviewSetup(last,open,high,low,close);
   SpRow(8,y,"Candle fecha",StringFormat("%02d:%02d",(int)(secs/60),(int)(secs%60))+
         (pv>0?"   COMPRA?":(pv<0?"   VENDA?":"")),pv>0?green:(pv<0?red:gray));
  }

void UpdatePanel(const int rates_total,const datetime &time[],const double &open[],
                 const double &high[],const double &low[],const double &close[])
  {
   if(!InpShowPanel)return;
   if(InpPanelStyle==PANEL_SIMPLE){UpdatePanelSimple(rates_total,time,open,high,low,close);return;}
   int last=rates_total-1,k=rates_total-2;
   if(k<25)return;
   PanelBackground();

   PanelText(0,"NQ12 HULL21 PULLBACK  |  regras do EA v1.15",clrWhite);

   bool isM20=(_Period==PERIOD_M20);
   PanelText(1,"Ativo: "+_Symbol+"   TF: "+StringSubstr(EnumToString((ENUM_TIMEFRAMES)_Period),7)+
             (isM20?"   (igual ao EA)":"   ATENCAO: EA opera em M20!"),isM20?clrSilver:clrOrange);

   // Tendencia no ultimo candle fechado
   bool hullUp=(gHull[k]!=EMPTY_VALUE && gHull[k-1]!=EMPTY_VALUE && gHull[k]>gHull[k-1]);
   bool above=(close[k]>gEma[k]);
   string trend;color tc;
   if(hullUp && above){trend="ALTA (Hull subindo, preco > EMA55) - so COMPRAS";tc=clrLime;}
   else if(!hullUp && !above){trend="BAIXA (Hull caindo, preco < EMA55) - so VENDAS";tc=clrTomato;}
   else {trend="SEM ALINHAMENTO (Hull x EMA55) - sem setup";tc=clrGold;}
   PanelText(2,"Tendencia: "+trend,tc);

   PanelText(3,"Hull21 "+Px(gHull[k])+"  EMA55 "+Px(gEma[k])+"  ATR14 "+Px(gAtr[k]),clrSilver);

   double distAtr=(gAtr[k]>0.?(close[k]-gHull[k])/gAtr[k]:0.);
   PanelText(4,"Mercado: preco "+(distAtr>=0.?"+":"")+DoubleToString(distAtr,2)+
             " ATR da Hull | ATR em pontos "+DoubleToString(gAtr[k]/_Point,0),clrSilver);

   long secs=(long)(time[last]+PeriodSeconds()-TimeCurrent());
   if(secs<0)secs=0;
   string cd=StringFormat("%02d:%02d",(int)(secs/60),(int)(secs%60));
   int pv=PreviewSetup(last,open,high,low,close);
   string ps=(pv>0?"possivel COMPRA (NAO confirmado)":(pv<0?"possivel VENDA (NAO confirmado)":"sem setup"));
   PanelText(5,"Candle atual: "+ps+" | fecha em "+cd,pv>0?clrPaleGreen:(pv<0?clrLightPink:clrGray));

   if(gLastSide!=0)
     {
      PanelText(6,"Ultimo sinal: "+(gLastSide>0?"COMPRA":"VENDA")+"  candle "+
                TimeToString(gLastSigTime,TIME_DATE|TIME_MINUTES),gLastSide>0?clrLime:clrTomato);
      string tpTxt=(InpExitMode==EXIT_SINGLE_TP?"TP "+Px(gLastTP):
                    "TP1 "+Px(gLastEntry+gLastSide*MathAbs(gLastEntry-gLastSL))+
                    " TP2 "+Px(gLastEntry+gLastSide*1.5*MathAbs(gLastEntry-gLastSL)));
      PanelText(7,"  Entrada "+Px(gLastEntry)+"  SL "+Px(gLastSL)+"  "+tpTxt,clrSilver);
     }
   else
     {
      PanelText(6,"Ultimo sinal: nenhum no historico carregado",clrGray);
      PanelText(7," ",clrGray);
     }

   if(gInTrade)
     {
      double rNow=(gDist>0.?gSide*(close[last]-gEntry)/gDist:0.);
      string st=(InpExitMode==EXIT_THIRDS?(gStage==0?"":(gStage==1?" | TP1 ok":" | TP1+TP2 ok, runner")):"");
      PanelText(8,"Situacao: EM OPERACAO "+(gSide>0?"COMPRA":"VENDA")+" | R atual "+
                (rNow>=0.?"+":"")+DoubleToString(rNow,2)+st,rNow>=0.?clrLime:clrTomato);
     }
   else
      PanelText(8,"Situacao: FORA - aguardando sinal | ultimo: "+gLastResult,clrSilver);

   PanelText(9,StringFormat("Historico: %d sinais | TP %d | SL %d | Tempo %d | Soma %+.1fR",
                            gSignals,gWinTP,gLossSL,gTimeOut,gSumR),clrSilver);
   double openPts=(gInTrade?gSide*(close[last]-gEntry)/_Point:0.);
   PanelText(10,"PONTOS: total "+PtsTxt(gTotalPts)+" | ultimo "+PtsTxt(gLastPts)+
             (gInTrade?" | aberto "+PtsTxt(openPts):""),gTotalPts>=0.?clrLime:clrRed);
   PanelText(11,"Saida: "+(InpExitMode==EXIT_SINGLE_TP?"TP unico "+DoubleToString(InpTP_R,2)+"R":"tercos 1R/1.5R+runner")+
             " | 1 posicao: "+(InpOnePosition?"SIM":"NAO")+" | sem spread/custos",clrGray);
  }

//+------------------------------------------------------------------+
void ResetState()
  {
   ObjectsDeleteAll(0,PFX);
   gNextBar=0;gLateral=0;
   gInTrade=false;gSide=0;gEntryBar=-1;gStage=0;gTradeId=0;
   gEntry=gSL=gTP=gTP1=gTP2=gDist=gRealR=gStop=gBest=0.;gRemain=1.;gDrawn=false;
   gLastSide=0;gLastSigTime=0;gLastEntry=gLastSL=gLastTP=0.;gLastResult="-";
   gSignals=gBlocked=gWinTP=gLossSL=gTimeOut=gReplaced=gWins=gLosses=0;gSumR=0.;gGrossW=gGrossL=0.;
   gSigBar=-1;gSigTextPrice=0.;gTotalPts=0.;gLastPts=0.;
  }

//+------------------------------------------------------------------+
int OnInit()
  {
   SetIndexBuffer(0,gHull,INDICATOR_DATA);
   SetIndexBuffer(1,gHullClr,INDICATOR_COLOR_INDEX);
   SetIndexBuffer(2,gEma,INDICATOR_DATA);
   SetIndexBuffer(3,gBuy,INDICATOR_DATA);
   SetIndexBuffer(4,gSell,INDICATOR_DATA);
   SetIndexBuffer(5,gAtr,INDICATOR_CALCULATIONS);
   SetIndexBuffer(6,gDiff,INDICATOR_CALCULATIONS);
   SetIndexBuffer(7,gPdm,INDICATOR_CALCULATIONS);
   SetIndexBuffer(8,gMdm,INDICATOR_CALCULATIONS);
   SetIndexBuffer(9,gAdx,INDICATOR_CALCULATIONS);
   ArraySetAsSeries(gPdm,false);ArraySetAsSeries(gMdm,false);ArraySetAsSeries(gAdx,false);
   ArraySetAsSeries(gHull,false);ArraySetAsSeries(gHullClr,false);ArraySetAsSeries(gEma,false);
   ArraySetAsSeries(gBuy,false);ArraySetAsSeries(gSell,false);
   ArraySetAsSeries(gAtr,false);ArraySetAsSeries(gDiff,false);

   PlotIndexSetInteger(2,PLOT_ARROW,233);
   PlotIndexSetInteger(3,PLOT_ARROW,234);
   for(int p=0;p<4;p++)PlotIndexSetDouble(p,PLOT_EMPTY_VALUE,EMPTY_VALUE);
   PlotIndexSetInteger(0,PLOT_DRAW_BEGIN,25);
   PlotIndexSetInteger(1,PLOT_DRAW_BEGIN,55);

   IndicatorSetString(INDICATOR_SHORTNAME,"NQ Hull21 sem lateral");
   IndicatorSetInteger(INDICATOR_DIGITS,_Digits);

   gTick=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   if(gTick<=0.)gTick=_Point;
   int tfMin=PeriodSeconds(_Period)/60;
   gRunnerBars=(tfMin>0?R_RUNNER_MIN/tfMin:288);
   if(gRunnerBars<1)gRunnerBars=1;

   if(InpTP_R<0.5 || InpTP_R>10. || InpWarmBars<25 || InpLevelsLookback<0 || InpLevelBars<1)
     {
      Print("NQ12 Hull21 indicador: parametros invalidos (TP_R 0.5-10, WarmBars>=25).");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(_Period!=PERIOD_M20)
      Print("NQ12 Hull21 indicador: o EA v1.15 opera em M20. Neste TF os sinais NAO serao os mesmos do EA.");
   ResetState();
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   ObjectsDeleteAll(0,PFX);
   ChartRedraw();
  }

//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,const int prev_calculated,
                const datetime &time[],const double &open[],const double &high[],
                const double &low[],const double &close[],const long &tick_volume[],
                const long &volume[],const int &spread[])
  {
   ArraySetAsSeries(time,false);ArraySetAsSeries(open,false);ArraySetAsSeries(high,false);
   ArraySetAsSeries(low,false);ArraySetAsSeries(close,false);
   if(rates_total<60)return 0;

   int start;
   if(prev_calculated<=0 || prev_calculated>rates_total)
     {ResetState();start=0;}
   else start=prev_calculated-1;

   //--- indicadores (mesmas formulas do EA)
   for(int i=start;i<rates_total;i++)
     {
      double tr=(i>0?MathMax(high[i]-low[i],MathMax(MathAbs(high[i]-close[i-1]),MathAbs(low[i]-close[i-1])))
                    :high[i]-low[i]);
      if(i==0){gAtr[i]=tr;gEma[i]=close[i];gPdm[i]=0.;gMdm[i]=0.;gAdx[i]=0.;}
      else
        {
         gAtr[i]=R_ATR_ALPHA*tr+(1.-R_ATR_ALPHA)*gAtr[i-1];
         gEma[i]=R_EMA55_ALPHA*close[i]+(1.-R_EMA55_ALPHA)*gEma[i-1];
         // ADX(14) - suavizacao de Wilder (1/14), igual ao backtest
         double up=high[i]-high[i-1],dn=low[i-1]-low[i];
         double pdm=(up>dn && up>0.?up:0.),mdm=(dn>up && dn>0.?dn:0.);
         const double a14=1./14.;
         gPdm[i]=a14*pdm+(1.-a14)*gPdm[i-1];
         gMdm[i]=a14*mdm+(1.-a14)*gMdm[i-1];
         double atr=MathMax(gAtr[i],1e-9);
         double pdi=100.*gPdm[i]/atr,mdi=100.*gMdm[i]/atr;
         double dx=100.*MathAbs(pdi-mdi)/MathMax(pdi+mdi,1e-9);
         gAdx[i]=a14*dx+(1.-a14)*gAdx[i-1];
        }
      // HMA21 do EA: WMA5(2*WMA10(close) - WMA21(close))
      gDiff[i]=(i>=20?2.*WmaClose(close,i,10)-WmaClose(close,i,21):EMPTY_VALUE);
      if(i>=24)
        {
         double t=0.;
         for(int k=0;k<5;k++)t+=(5.-k)*gDiff[i-k];
         gHull[i]=t/15.;
        }
      else gHull[i]=EMPTY_VALUE;
      gHullClr[i]=((i>24 && gHull[i]<gHull[i-1])?1.:0.);
      if(i>=gNextBar){gBuy[i]=EMPTY_VALUE;gSell[i]=EMPTY_VALUE;}
     }

   //--- sinais: somente candles FECHADOS (0..rates_total-2)
   bool live=(prev_calculated>0);
   for(int k=MathMax(gNextBar,1);k<=rates_total-2;k++)
     {
      ManageTrade(k,time,high,low,close);
      int side=0;double stop=0.;
      if(!EvaluateSignal(k,rates_total,open,high,low,close,side,stop))continue;
      if(InpOnePosition && gInTrade)
        {
         gBlocked++;
         if(InpShowBlocked)DrawBlocked(k,time[k],side>0?low[k]-0.3*gAtr[k]:high[k]+0.3*gAtr[k]);
         continue;
        }
      if(gInTrade) // somente quando "1 posicao" esta desligado
         CloseTrade(k,time,"SUBST",gRealR+gRemain*(gDist>0.?gSide*(close[k]-gEntry)/gDist:0.),close[k]);
      if(!OpenTrade(k,side,stop,rates_total,time,open))continue;
      gSignals++;
      if(side>0)gBuy[k]=low[k]-0.3*gAtr[k];
      else gSell[k]=high[k]+0.3*gAtr[k];
      gSigBar=k;
      gSigTextPrice=(side>0?low[k]-0.75*gAtr[k]:high[k]+0.75*gAtr[k]);
      if(gMarkTrade)
         SetPointsText(time[k],gSigTextPrice,side,"aberto",clrGray);
      gLastSide=side;gLastSigTime=time[k];
      gLastEntry=gEntry;gLastSL=gSL;gLastTP=gTP;
      if(live && k==rates_total-2)FireAlert(side,time[k]);
     }
   if(rates_total-1>gNextBar && gInTrade && gDrawn)ExtendTradeLevels(time[rates_total-1]);
   gNextBar=rates_total-1;
   LiveExitCheck(rates_total-1,time,high,low);

   UpdatePanel(rates_total,time,open,high,low,close);
   return rates_total;
  }
//+------------------------------------------------------------------+
