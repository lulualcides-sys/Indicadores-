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
   MODE_TOQUE_3TF=2   // Toque nas bandas dos 3 tempos (M15+M30+H1)
};

input group "=== Bandas de Bollinger ==="
input int     InpPeriod     = 20;     // Período das bandas
input double  InpDev        = 2.0;    // Desvio padrão
input group "=== Sinais ==="
input EMode   InpMode       = MODE_TOQUE_3TF; // Estratégia dos sinais
input double  InpNearPct    = 10.0;   // Distância máxima da banda para contar como toque (% da largura)
input double  InpTrendPB    = 0.50;   // %B de tendência (só no modo Pullback)
input group "=== Exibição ==="
input bool    InpShowM15    = true;   // Mostrar bandas do M15
input bool    InpShowM30    = true;   // Mostrar bandas do M30
input bool    InpShowH1     = true;   // Mostrar bandas do H1
input bool    InpPanel      = true;   // Mostrar painel de %B
input int     InpMaxBars    = 3000;   // Quantidade de velas do histórico
input group "=== Alertas ==="
input bool    InpAlert      = true;   // Alerta sonoro/janela no sinal
input bool    InpPush       = false;  // Notificação no celular (MT5 mobile)

ENUM_TIMEFRAMES TF[3] = {PERIOD_M15, PERIOD_M30, PERIOD_H1};
string          TFN[3] = {"M15","M30","H1"};
int    hBB[3];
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
   IndicatorSetString(INDICATOR_SHORTNAME,"BB Confluencia MTF");
   return INIT_SUCCEEDED;
}

void OnDeinit(const int r){ for(int k=0;k<3;k++) IndicatorRelease(hBB[k]); Comment(""); }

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
         if(InpAlert) Alert(msg);
         if(InpPush)  SendNotification(msg);
      }
   }

   if(InpPanel)
   {
      string st = (pb[2]>InpTrendPB && pb[1]>InpTrendPB) ? "ALTA (H1+M30 acima da media)" :
                  (pb[2]<1-InpTrendPB && pb[1]<1-InpTrendPB) ? "BAIXA (H1+M30 abaixo da media)" : "SEM CONFLUENCIA";
      Comment(StringFormat("BB Confluencia MTF (20,2) - velas fechadas\n%%B M15: %.2f\n%%B M30: %.2f\n%%B H1 : %.2f\nEstado: %s",
              pb[0],pb[1],pb[2],st));
   }
   return total;
}
