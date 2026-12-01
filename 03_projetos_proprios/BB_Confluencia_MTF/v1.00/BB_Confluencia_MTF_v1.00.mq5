//+------------------------------------------------------------------+
//| BB CONFLUENCIA MTF v1.00 - Bollinger 20/2 em M15 + M30 + H1       |
//| Desenha as 3 bandas no grafico, painel de %B e setas de confluencia|
//| Sem repintura: usa somente velas FECHADAS de cada timeframe.      |
//| Apenas visual/alertas: nao envia ordens.                          |
//+------------------------------------------------------------------+
#property copyright "Nexus - indicador original (2026)"
#property version   "1.00"
#property description "Bollinger 20/2 M15/M30/H1, %B por TF, setas BUY/SELL de confluencia"
#property indicator_chart_window
#property indicator_buffers 11
#property indicator_plots   11
#property indicator_label1 "M15 Superior"
#property indicator_type1  DRAW_LINE
#property indicator_color1 clrDodgerBlue
#property indicator_label2 "M15 Media"
#property indicator_type2  DRAW_LINE
#property indicator_color2 clrDarkOrange
#property indicator_label3 "M15 Inferior"
#property indicator_type3  DRAW_LINE
#property indicator_color3 clrDodgerBlue
#property indicator_label4 "M30 Superior"
#property indicator_type4  DRAW_LINE
#property indicator_color4 clrMediumPurple
#property indicator_style4 STYLE_DASH
#property indicator_label5 "M30 Media"
#property indicator_type5  DRAW_LINE
#property indicator_color5 clrGold
#property indicator_style5 STYLE_DASH
#property indicator_label6 "M30 Inferior"
#property indicator_type6  DRAW_LINE
#property indicator_color6 clrMediumPurple
#property indicator_style6 STYLE_DASH
#property indicator_label7 "H1 Superior"
#property indicator_type7  DRAW_LINE
#property indicator_color7 clrRed
#property indicator_width7 2
#property indicator_label8 "H1 Media"
#property indicator_type8  DRAW_LINE
#property indicator_color8 clrYellow
#property indicator_width8 2
#property indicator_label9 "H1 Inferior"
#property indicator_type9  DRAW_LINE
#property indicator_color9 clrRed
#property indicator_width9 2
#property indicator_label10 "BUY confluencia"
#property indicator_type10  DRAW_ARROW
#property indicator_color10 clrLime
#property indicator_width10 2
#property indicator_label11 "SELL confluencia"
#property indicator_type11  DRAW_ARROW
#property indicator_color11 clrTomato
#property indicator_width11 2

enum EMode
{
   MODE_PULLBACK=0,   // Pullback na média (seguir tendência)
   MODE_REVERSAO=1,   // Reversão: furou a banda e voltou
   MODE_TOQUE_3TF=2,  // Toque nas bandas dos 3 tempos: contra (perdeu no backtest)
   MODE_ROMPIMENTO=3  // Rompimento 3 tempos: a favor (positivo no backtest)
};

input group "=== Bandas de Bollinger ==="
input int     InpPeriod     = 20;     // Período das bandas
input double  InpDev        = 2.0;    // Desvio padrão
input group "=== Sinais ==="
input EMode   InpMode       = MODE_ROMPIMENTO; // Estratégia dos sinais
input double  InpNearPct    = 10.0;   // Distância máxima da banda para contar como toque (% da largura)
input double  InpTrendPB    = 0.50;   // %B de tendência (só no modo Pullback)
input group "=== Operação simulada (SL / TP) ==="
input bool    InpFixedPts   = true;   // SL/TP fixos em pontos (testado: SL 1100 / TP 3300)
input int     InpSLPts      = 1100;   // SL em pontos (1100 = 11,00 no preço do ouro)
input int     InpTPPts      = 3300;   // TP em pontos (3300 = 33,00)
input bool    InpTrail      = false;  // Stop móvel (trailing)
input int     InpTrailStart = 1500;   // Stop móvel: começa após ganhar X pontos
input int     InpTrailDist  = 1100;   // Stop móvel: distância do topo/fundo (pontos)
input bool    InpTrailNoTP  = true;   // Stop móvel: remover o TP (deixar correr)
input double  InpSLBufferATR = 0.30;  // Folga do SL além da máxima/mínima da vela do sinal (x ATR)
input double  InpTP1R       = 1.00;   // TP1 (múltiplo do risco R)
input double  InpTP2R       = 1.50;   // TP2 (múltiplo do risco R)
input double  InpTP3R       = 2.00;   // TP3 (múltiplo do risco R)
input int     InpMaxHoldBars = 96;    // Máximo de velas aberta (fecha no preço se não bater SL/TP)
input bool    InpShowLevels = true;   // Mostrar Entrada / SL / TP1 / TP2 / TP3 no gráfico
input bool    InpShowResult = true;   // Mostrar resultado (+pts / x -pts) em cada seta
input group "=== Exibição ==="
input bool    InpShowM15    = true;   // Mostrar bandas do M15
input bool    InpShowM30    = true;   // Mostrar bandas do M30
input bool    InpShowH1     = true;   // Mostrar bandas do H1
input bool    InpPanel      = true;   // Mostrar painel de %B
input int     InpMaxBars    = 3000;   // Quantidade de velas do histórico
input group "=== Alertas ==="
input bool    InpSound      = true;   // Som no sinal
input string  InpSoundFile  = "alert.wav"; // Arquivo de som
input bool    InpAlert      = false;  // Janela de alerta no sinal
input bool    InpPush       = false;  // Notificação no celular (MT5 mobile)

ENUM_TIMEFRAMES TF[3] = {PERIOD_M15, PERIOD_M30, PERIOD_H1};
string          TFN[3] = {"M15","M30","H1"};
int    hBB[3];
int    hATR;
string g_prefix;
datetime g_lastSim=0;
double B0[],B1[],B2[],B3[],B4[],B5[],B6[],B7[],B8[],BBuy[],BSell[];
datetime lastAlertBar = 0;

int OnInit()
{
   if(PeriodSeconds() > PeriodSeconds(PERIOD_M15))
      Print("Aviso: use em grafico M15 ou menor para ver as 3 bandas com precisao.");
   SetIndexBuffer(0,B0); SetIndexBuffer(1,B1); SetIndexBuffer(2,B2);
   SetIndexBuffer(3,B3); SetIndexBuffer(4,B4); SetIndexBuffer(5,B5);
   SetIndexBuffer(6,B6); SetIndexBuffer(7,B7); SetIndexBuffer(8,B8);
   SetIndexBuffer(9,BBuy); SetIndexBuffer(10,BSell);
   for(int p=0;p<11;p++) PlotIndexSetDouble(p,PLOT_EMPTY_VALUE,EMPTY_VALUE);
   PlotIndexSetInteger(9,PLOT_ARROW,233);
   PlotIndexSetInteger(10,PLOT_ARROW,234);
   for(int k=0;k<3;k++)
   {
      hBB[k] = iBands(_Symbol,TF[k],InpPeriod,0,InpDev,PRICE_CLOSE);
      if(hBB[k]==INVALID_HANDLE) return INIT_FAILED;
   }
   hATR = iATR(_Symbol,_Period,14);
   if(hATR==INVALID_HANDLE) return INIT_FAILED;
   if(InpTP1R<=0 || InpTP2R<InpTP1R || InpTP3R<InpTP2R || InpMaxHoldBars<1) return INIT_PARAMETERS_INCORRECT;
   g_prefix="BBMTF_"+IntegerToString((long)ChartID())+"_";
   IndicatorSetString(INDICATOR_SHORTNAME,"BB Confluencia MTF");
   return INIT_SUCCEEDED;
}

void OnDeinit(const int r){ for(int k=0;k<3;k++) IndicatorRelease(hBB[k]); IndicatorRelease(hATR); ObjectsDeleteAll(0,g_prefix); }

void Txt(const string id,datetime t,double price,string label,color c,int size=8)
{
   string n=g_prefix+id; ObjectDelete(0,n);
   if(!ObjectCreate(0,n,OBJ_TEXT,0,t,price)) return;
   ObjectSetString(0,n,OBJPROP_TEXT,label); ObjectSetString(0,n,OBJPROP_FONT,"Tahoma");
   ObjectSetInteger(0,n,OBJPROP_FONTSIZE,size); ObjectSetInteger(0,n,OBJPROP_COLOR,c);
   ObjectSetInteger(0,n,OBJPROP_ANCHOR,ANCHOR_LEFT); ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
}
void Lvl(const string id,datetime a,datetime b,double price,color c,ENUM_LINE_STYLE st)
{
   string n=g_prefix+id; ObjectDelete(0,n);
   if(!ObjectCreate(0,n,OBJ_TREND,0,a,price,b,price)) return;
   ObjectSetInteger(0,n,OBJPROP_COLOR,c); ObjectSetInteger(0,n,OBJPROP_STYLE,st);
   ObjectSetInteger(0,n,OBJPROP_RAY_RIGHT,false); ObjectSetInteger(0,n,OBJPROP_HIDDEN,true);
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
}
void HUD(const string key,int y,string label,color c,int size=9)
{
   string n=g_prefix+"HUD_"+key;
   if(ObjectFind(0,n)<0)
   {
      ObjectCreate(0,n,OBJ_LABEL,0,0,0);
      ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_RIGHT_UPPER); ObjectSetInteger(0,n,OBJPROP_ANCHOR,ANCHOR_RIGHT_UPPER);
      ObjectSetInteger(0,n,OBJPROP_XDISTANCE,16); ObjectSetString(0,n,OBJPROP_FONT,"Tahoma");
      ObjectSetInteger(0,n,OBJPROP_HIDDEN,true); ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
   }
   ObjectSetInteger(0,n,OBJPROP_YDISTANCE,y); ObjectSetInteger(0,n,OBJPROP_COLOR,c);
   ObjectSetInteger(0,n,OBJPROP_FONTSIZE,size); ObjectSetString(0,n,OBJPROP_TEXT,label);
}

// Simula as operacoes (uma por vez): entrada na abertura da vela seguinte ao sinal,
// 1/3 da posicao em cada TP, SL unico. Vela que toca SL e TP juntos conta SL (conservador).
int g_green=0,g_red=0,g_neutral=0,g_open=0; double g_net=0;
void Simulate(const int total,const datetime &time[],const double &open[],const double &high[],
              const double &low[],const double &close[])
{
   ObjectsDeleteAll(0,g_prefix+"R_"); ObjectsDeleteAll(0,g_prefix+"L_");
   g_green=g_red=g_neutral=g_open=0; g_net=0;
   double atr[]; ArraySetAsSeries(atr,false);
   if(CopyBuffer(hATR,0,0,total,atr)!=total) return;
   int from=MathMax(1,total-InpMaxBars);
   int i=from;
   while(i<total-1)
   {
      int dir = (BBuy[i]!=EMPTY_VALUE) ? 1 : (BSell[i]!=EMPTY_VALUE ? -1 : 0);
      if(dir==0){ i++; continue; }
      int e=i+1; double entry=open[e];
      double sl = dir==1 ? low[i]-InpSLBufferATR*atr[i] : high[i]+InpSLBufferATR*atr[i];
      if(InpFixedPts) sl = entry - dir*InpSLPts*_Point;
      double R = MathAbs(entry-sl);
      if(R<=_Point || (dir==1 && sl>=entry) || (dir==-1 && sl<=entry)){ i++; continue; }
      double tp[3]; tp[0]=entry+dir*InpTP1R*R; tp[1]=entry+dir*InpTP2R*R; tp[2]=entry+dir*InpTP3R*R;
      if(InpFixedPts){ tp[0]=tp[1]=tp[2]=entry+dir*InpTPPts*_Point; }
      if(InpTrail && InpTrailNoTP){ tp[0]=tp[1]=tp[2]=entry+dir*1e6*_Point; }
      double best=entry;
      bool done[3]={false,false,false}; double pts=0; int left=3; int j=e; bool closed=false;
      for(; j<total-1; j++)              // somente velas fechadas
      {
         bool hitSL = dir==1 ? low[j]<=sl : high[j]>=sl;
         if(hitSL){ pts += left*(dir*(sl-entry))/_Point/3.0; left=0; closed=true; break; }
         for(int k=0;k<3;k++) if(!done[k] && (dir==1 ? high[j]>=tp[k] : low[j]<=tp[k]))
         { done[k]=true; left--; pts += (dir*(tp[k]-entry))/_Point/3.0; }
         if(left==0){ closed=true; break; }
         best = dir==1 ? MathMax(best,high[j]) : MathMin(best,low[j]);
         if(InpTrail && dir*(best-entry)>=InpTrailStart*_Point)
         {  double ns=best-dir*InpTrailDist*_Point; if((ns-sl)*dir>0) sl=ns; }
         if(j-e+1>=InpMaxHoldBars){ pts += left*(dir*(close[j]-entry))/_Point/3.0; left=0; closed=true; break; }
      }
      string id=IntegerToString((long)time[i]);
      if(closed)
      {
         g_net+=pts; int r=(int)MathRound(pts);
         if(r>0) g_green++; else if(r<0) g_red++; else g_neutral++;
         if(InpShowResult)
         {
            double y = dir==1 ? BBuy[i]-(high[i]-low[i])*0.6-_Point*20 : BSell[i]+(high[i]-low[i])*0.6+_Point*20;
            Txt("R_"+id,time[i],y,(r>0?"+":(r<0?"x ":""))+IntegerToString(r)+" pts",(r>0?clrLimeGreen:(r<0?clrTomato:clrSilver)));
         }
         i=j+1;
      }
      else
      {  // operacao aberta: desenha niveis ate a vela atual
         g_open=1;
         if(InpShowLevels)
         {
            datetime end=time[total-1]+PeriodSeconds()*5;
            Lvl("L_ENT",time[e],end,entry,clrDodgerBlue,STYLE_DOT);
            Lvl("L_SL",time[e],end,sl,clrTomato,STYLE_DASH);
            Lvl("L_TP1",time[e],end,tp[0],done[0]?clrGray:clrLimeGreen,STYLE_DASH);
            Lvl("L_TP2",time[e],end,tp[1],done[1]?clrGray:clrLimeGreen,STYLE_DASH);
            Lvl("L_TP3",time[e],end,tp[2],done[2]?clrGray:clrGreen,STYLE_DASH);
            Txt("L_TENT",end,entry,"ENT "+DoubleToString(entry,_Digits),clrDodgerBlue);
            Txt("L_TSL",end,sl,"SL "+DoubleToString(sl,_Digits),clrTomato);
            Txt("L_TTP1",end,tp[0],"TP1 "+DoubleToString(tp[0],_Digits),clrLimeGreen);
            Txt("L_TTP2",end,tp[1],"TP2 "+DoubleToString(tp[1],_Digits),clrLimeGreen);
            Txt("L_TTP3",end,tp[2],"TP3 "+DoubleToString(tp[2],_Digits),clrGreen);
         }
         break;
      }
   }
}

// Ultima vela FECHADA do timeframe tf no instante 'at' (fechamento da vela do grafico).
int ClosedShift(ENUM_TIMEFRAMES tf, datetime at)
{
   int s = iBarShift(_Symbol,tf,at-1,false);
   if(s<0) return -1;
   datetime t = iTime(_Symbol,tf,s);
   if(t + PeriodSeconds(tf) > at) s++;   // ainda em formacao -> usa a anterior
   return s;
}

bool GetBB(int k,int s,double &up,double &mid,double &lo,double &cl,double &lw,double &hi)
{
   double a[1];
   if(CopyBuffer(hBB[k],0,s,1,a)!=1) return false; mid=a[0];
   if(CopyBuffer(hBB[k],1,s,1,a)!=1) return false; up=a[0];
   if(CopyBuffer(hBB[k],2,s,1,a)!=1) return false; lo=a[0];
   cl=iClose(_Symbol,TF[k],s); lw=iLow(_Symbol,TF[k],s); hi=iHigh(_Symbol,TF[k],s);
   return (up>lo && cl>0);
}

int OnCalculate(const int total,const int prev,const datetime &time[],const double &open[],
                const double &high[],const double &low[],const double &close[],
                const long &tv[],const long &vol[],const int &spr[])
{
   for(int k=0;k<3;k++) if(BarsCalculated(hBB[k])<InpPeriod) return 0;
   int start = (prev>0) ? prev-1 : MathMax(0,total-InpMaxBars);
   if(prev==0) { ArrayInitialize(BBuy,EMPTY_VALUE); ArrayInitialize(BSell,EMPTY_VALUE);
                 for(int i=0;i<start;i++){B0[i]=B1[i]=B2[i]=B3[i]=B4[i]=B5[i]=B6[i]=B7[i]=B8[i]=EMPTY_VALUE;} }
   int ps = PeriodSeconds();
   double pb[3]; ArrayInitialize(pb,0.5);

   for(int i=start;i<total;i++)
   {
      bool closedBar = (i < total-1);
      datetime at = closedBar ? time[i]+ps : TimeCurrent()+1;
      BBuy[i]=EMPTY_VALUE; BSell[i]=EMPTY_VALUE;
      double up[3],mid[3],lo[3],cl[3],lw[3],hi[3]; bool ok=true;
      int s15=-1;
      for(int k=0;k<3;k++)
      {
         int s = ClosedShift(TF[k],at);
         if(k==0) s15=s;
         if(s<0 || !GetBB(k,s,up[k],mid[k],lo[k],cl[k],lw[k],hi[k])) { ok=false; break; }
         pb[k] = (cl[k]-lo[k])/(up[k]-lo[k]);
      }
      if(!ok){ B0[i]=B1[i]=B2[i]=B3[i]=B4[i]=B5[i]=B6[i]=B7[i]=B8[i]=EMPTY_VALUE; continue; }
      B0[i]=InpShowM15?up[0]:EMPTY_VALUE; B1[i]=InpShowM15?mid[0]:EMPTY_VALUE; B2[i]=InpShowM15?lo[0]:EMPTY_VALUE;
      B3[i]=InpShowM30?up[1]:EMPTY_VALUE; B4[i]=InpShowM30?mid[1]:EMPTY_VALUE; B5[i]=InpShowM30?lo[1]:EMPTY_VALUE;
      B6[i]=InpShowH1 ?up[2]:EMPTY_VALUE; B7[i]=InpShowH1 ?mid[2]:EMPTY_VALUE; B8[i]=InpShowH1 ?lo[2]:EMPTY_VALUE;

      if(!closedBar) continue;                       // seta so em vela fechada
      // so avalia quando uma vela M15 acabou de fechar nesta vela do grafico
      datetime t15 = iTime(_Symbol,PERIOD_M15,s15);
      if(t15+PeriodSeconds(PERIOD_M15) <= time[i]) continue;

      bool buy=false, sell=false;
      if(InpMode==MODE_PULLBACK)
      {  // tendencia H1+M30, M15 testa a media e fecha a favor
         buy  = pb[2]>InpTrendPB && pb[1]>InpTrendPB && lw[0]<=mid[0] && cl[0]>mid[0];
         sell = pb[2]<1.0-InpTrendPB && pb[1]<1.0-InpTrendPB && hi[0]>=mid[0] && cl[0]<mid[0];
      }
      else if(InpMode==MODE_TOQUE_3TF)
      {  // vela M15 fechada chegou perto da banda SUPERIOR das 3 -> SELL; da INFERIOR das 3 -> BUY
         bool nearUp=true, nearLo=true;
         for(int k=0;k<3;k++)
         {
            double tol=(up[k]-lo[k])*InpNearPct/100.0;
            if(hi[0] < up[k]-tol) nearUp=false;
            if(lw[0] > lo[k]+tol) nearLo=false;
         }
         sell = nearUp && !nearLo;
         buy  = nearLo && !nearUp;
      }
      else if(InpMode==MODE_ROMPIMENTO)
      {  // tocou a banda SUPERIOR das 3, M15 fechou dentro da banda e media H1 subindo (vs 4h) -> BUY
         bool nearUp=true, nearLo=true;
         for(int k=0;k<3;k++)
         {
            double tol=(up[k]-lo[k])*InpNearPct/100.0;
            if(hi[0] < up[k]-tol) nearUp=false;
            if(lw[0] > lo[k]+tol) nearLo=false;
         }
         double a[1]; double midOld=mid[2];
         int sH=ClosedShift(PERIOD_H1,at);
         if(sH>=0 && CopyBuffer(hBB[2],0,sH+4,1,a)==1) midOld=a[0];
         buy  = nearUp && !nearLo && cl[0]<up[0] && mid[2]>midOld;
         sell = nearLo && !nearUp && cl[0]>lo[0] && mid[2]<midOld;
      }
      else
      {  // reversao: M15 rompe banda externa e volta para dentro, alinhado com M30 e H1 esticados
         buy  = lw[0]<=lo[0] && cl[0]>lo[0] && pb[1]<0.2 && pb[2]<0.3;
         sell = hi[0]>=up[0] && cl[0]<up[0] && pb[1]>0.8 && pb[2]>0.7;
      }
      double off = (high[i]-low[i])*0.3 + _Point*10;
      if(buy)  BBuy[i]  = low[i]-off;
      if(sell) BSell[i] = high[i]+off;

      if((buy||sell) && i==total-2 && time[i]!=lastAlertBar && prev>0)
      {
         lastAlertBar=time[i];
         string msg=StringFormat("%s BB MTF %s | %%B M15 %.2f M30 %.2f H1 %.2f",_Symbol,buy?"BUY":"SELL",pb[0],pb[1],pb[2]);
         if(InpSound) PlaySound(InpSoundFile);
         if(InpAlert) Alert(msg);
         if(InpPush)  SendNotification(msg);
      }
   }

   if(time[total-1]!=g_lastSim){ g_lastSim=time[total-1]; Simulate(total,time,open,high,low,close); }
   if(InpPanel)
   {
      HUD("TITLE",15,"BB CONFLUENCIA MTF | "+StringSubstr(EnumToString(_Period),7),clrWhite,9);
      HUD("GREEN",37,"GREEN: "+IntegerToString(g_green),clrLimeGreen,9);
      HUD("RED",56,"RED: "+IntegerToString(g_red),clrTomato,9);
      int net=(int)MathRound(g_net);
      HUD("TOTAL",78,"TOTAL: "+(net>=0?"+":"")+IntegerToString(net)+" pts",(net>=0?clrLimeGreen:clrTomato),10);
      HUD("OPS",100,"Fechadas: "+IntegerToString(g_green+g_red+g_neutral)+" | Aberta: "+IntegerToString(g_open),clrSilver,8);
      HUD("PB",118,StringFormat("%%B  M15 %.2f | M30 %.2f | H1 %.2f",pb[0],pb[1],pb[2]),clrSilver,8);
      HUD("NOTE",136,(InpFixedPts?"Simulado | SL "+IntegerToString(InpSLPts)+" TP "+IntegerToString(InpTPPts)+" pts":"Simulado | 1/3 em TP1 TP2 TP3"),clrSilver,7);
   }
   ChartRedraw(0);
   return total;
}
