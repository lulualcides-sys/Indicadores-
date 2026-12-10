//+------------------------------------------------------------------+
//| NQ_BB_Celular.mq5 v1.60                                          |
//| Visual igual ao grafico do app: Bandas de Bollinger (azul),       |
//| media do meio e EMA rapida (laranja) e EMA lenta (verde).         |
//| Ajuste os periodos nos inputs se o app usar outros valores.       |
//+------------------------------------------------------------------+
#property copyright "NQ"
#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 8
#property indicator_plots   7
#property indicator_label7 "Linha %B (fechamentos)"
#property indicator_type7  DRAW_LINE
#property indicator_color7 clrDodgerBlue
#property indicator_width7 2
#property indicator_label6 "BB Area"
#property indicator_type6  DRAW_FILLING
#property indicator_color6 C'12,22,36',C'12,22,36'
#property indicator_label1 "BB Superior"
#property indicator_type1  DRAW_LINE
#property indicator_color1 clrDodgerBlue
#property indicator_label2 "BB Inferior"
#property indicator_type2  DRAW_LINE
#property indicator_color2 clrDodgerBlue
#property indicator_label3 "BB Meio"
#property indicator_type3  DRAW_LINE
#property indicator_color3 clrOrange
#property indicator_label4 "EMA rapida"
#property indicator_type4  DRAW_LINE
#property indicator_color4 clrOrange
#property indicator_label5 "EMA lenta"
#property indicator_type5  DRAW_LINE
#property indicator_color5 clrLimeGreen

input int    InpBBPer   = 20;   // Bollinger: periodo
input double InpBBDev   = 2.0;  // Bollinger: desvios
input int    InpEMARap  = 21;   // EMA rapida (laranja). 0 = esconde
input int    InpEMALen  = 0;    // EMA lenta (verde). 0 = esconde
input bool   InpFundo   = false;     // Fundo azul entre as bandas
input bool   InpLinhaPB = false;     // Linha do %B nas velas (liga os fechamentos)
input bool   InpBandasTracejadas = false; // Bandas cinza tracejadas (igual a janela do %B)

double bU[], bL[], bM[], eR[], eL[], fU[], fL[], pB[];

int OnInit()
{
   SetIndexBuffer(0, bU); SetIndexBuffer(1, bL); SetIndexBuffer(2, bM);
   SetIndexBuffer(3, eR); SetIndexBuffer(4, eL);
   SetIndexBuffer(5, fU); SetIndexBuffer(6, fL); SetIndexBuffer(7, pB);
   PlotIndexSetDouble(5, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   ChartSetInteger(0, CHART_FOREGROUND, false);   // area da banda fica atras das velas
   for(int i = 0; i < 7; i++) PlotIndexSetDouble(i, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   if(InpBandasTracejadas)
      for(int k = 0; k < 2; k++) { PlotIndexSetInteger(k, PLOT_LINE_STYLE, STYLE_DASH); PlotIndexSetInteger(k, PLOT_LINE_COLOR, clrGray); }
   PlotIndexSetInteger(2, PLOT_LINE_WIDTH, 1); PlotIndexSetInteger(3, PLOT_LINE_WIDTH, 1);
   IndicatorSetString(INDICATOR_SHORTNAME, "BB Celular(" + IntegerToString(InpBBPer) + "," + DoubleToString(InpBBDev, 1) + ")");
   return INIT_SUCCEEDED;
}

int OnCalculate(const int total, const int prev, const datetime &t[], const double &o[], const double &h[],
                const double &l[], const double &c[], const long &tv[], const long &v[], const int &sp[])
{
   int start = (prev > 0 ? prev - 1 : 0);
   double aR = 2.0 / (InpEMARap + 1.0), aL = 2.0 / (InpEMALen + 1.0);
   for(int i = start; i < total; i++)
   {
      pB[i] = (InpLinhaPB ? c[i] : EMPTY_VALUE);
      // EMAs
      if(i == 0) { eR[i] = c[i]; eL[i] = c[i]; }
      else { eR[i] = c[i] * aR + eR[i-1] * (1 - aR); eL[i] = c[i] * aL + eL[i-1] * (1 - aL); }
      // Bollinger (SMA + desvio padrao populacional, igual ao padrao)
      if(i < InpBBPer - 1) { bU[i] = bL[i] = bM[i] = fU[i] = fL[i] = EMPTY_VALUE; continue; }
      double s = 0, q = 0;
      for(int k = 0; k < InpBBPer; k++) s += c[i-k];
      double m = s / InpBBPer;
      for(int k = 0; k < InpBBPer; k++) q += (c[i-k] - m) * (c[i-k] - m);
      double d = MathSqrt(q / InpBBPer) * InpBBDev;
      bM[i] = m; bU[i] = m + d; bL[i] = m - d; fU[i] = (InpFundo ? bU[i] : EMPTY_VALUE); fL[i] = (InpFundo ? bL[i] : EMPTY_VALUE);
   }
   if(InpEMARap <= 0) ArrayInitialize(eR, EMPTY_VALUE);
   if(InpEMALen <= 0) ArrayInitialize(eL, EMPTY_VALUE);
   return total;
}
