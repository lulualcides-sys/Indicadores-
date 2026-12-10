//+------------------------------------------------------------------+
//| NQ_BB_PercentB.mq5 v1.20                                         |
//| Janela de baixo do app: %B da Bollinger.                          |
//| 1 = preco na banda de cima, 0 = na banda de baixo,               |
//| acima de 1 / abaixo de 0 = fora da banda.                         |
//+------------------------------------------------------------------+
#property copyright "NQ"
#property version   "1.00"
#property indicator_separate_window
#property indicator_buffers 3
#property indicator_plots   2
#property indicator_label1 "Faixa 0-1"
#property indicator_type1  DRAW_FILLING
#property indicator_color1 C'12,22,36',C'12,22,36'
#property indicator_label2 "%B"
#property indicator_type2  DRAW_LINE
#property indicator_color2 clrDodgerBlue
#property indicator_level1 0.0
#property indicator_level2 1.0
#property indicator_levelcolor clrGray
#property indicator_levelstyle STYLE_DASH

input int    InpBBPer = 20;   // Bollinger: periodo
input double InpBBDev = 2.0;  // Bollinger: desvios

double f1[], f0[], pb[];

int OnInit()
{
   SetIndexBuffer(0, f1); SetIndexBuffer(1, f0); SetIndexBuffer(2, pb);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetInteger(INDICATOR_DIGITS, 2);
   IndicatorSetString(INDICATOR_SHORTNAME, "%B(" + IntegerToString(InpBBPer) + "," + DoubleToString(InpBBDev, 1) + ")");
   return INIT_SUCCEEDED;
}

int OnCalculate(const int total, const int prev, const datetime &t[], const double &o[], const double &h[],
                const double &l[], const double &c[], const long &tv[], const long &v[], const int &sp[])
{
   int start = (prev > 0 ? prev - 1 : 0);
   for(int i = start; i < total; i++)
   {
      f1[i] = EMPTY_VALUE; f0[i] = EMPTY_VALUE;
      if(i < InpBBPer - 1) { pb[i] = EMPTY_VALUE; continue; }
      double s = 0, q = 0;
      for(int k = 0; k < InpBBPer; k++) s += c[i-k];
      double m = s / InpBBPer;
      for(int k = 0; k < InpBBPer; k++) q += (c[i-k] - m) * (c[i-k] - m);
      double d = MathSqrt(q / InpBBPer) * InpBBDev;
      pb[i] = (d > 0 ? (c[i] - (m - d)) / (2 * d) : 0.5);
   }
   return total;
}
