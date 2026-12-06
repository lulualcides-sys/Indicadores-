//+------------------------------------------------------------------+
//| Exportar_Velas.mq5 - salva as velas do grafico em CSV            |
//| Arquivo gerado: MQL5\Files\velas_<ativo>_<tempo>.csv             |
//+------------------------------------------------------------------+
#property script_show_inputs
#property version "1.00"
input int InpDias = 30; // Quantos dias para tras exportar

void OnStart()
{
   datetime ate = TimeCurrent(), de = ate - InpDias * 86400;
   MqlRates r[];
   int n = CopyRates(_Symbol, _Period, de, ate, r);
   if(n <= 0) { Alert("Sem velas: ", GetLastError()); return; }
   string nome = "velas_" + _Symbol + "_" + EnumToString(_Period) + ".csv";
   int h = FileOpen(nome, FILE_WRITE | FILE_CSV | FILE_ANSI, ',');
   if(h == INVALID_HANDLE) { Alert("Erro ao criar arquivo: ", GetLastError()); return; }
   FileWrite(h, "datetime", "open", "high", "low", "close", "tick_volume", "spread");
   for(int i = 0; i < n; i++)
      FileWrite(h, TimeToString(r[i].time, TIME_DATE | TIME_MINUTES),
                DoubleToString(r[i].open, _Digits), DoubleToString(r[i].high, _Digits),
                DoubleToString(r[i].low, _Digits), DoubleToString(r[i].close, _Digits),
                (long)r[i].tick_volume, r[i].spread);
   FileClose(h);
   Alert(n, " velas salvas em MQL5\\Files\\", nome);
}
