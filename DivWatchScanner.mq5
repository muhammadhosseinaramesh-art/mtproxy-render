//+------------------------------------------------------------------+
//| DivWatchScanner.mq5                                               |
//| Watchlist scanner: symbols with RECENT bullish divergence         |
//|                                                                    |
//| Scans every symbol in Market Watch using the DivViewer divergence |
//| detection logic and lists symbols where a BULLISH divergence       |
//| (any type: RD / ED / HD) has its SECOND (right/most recent)        |
//| reference pivot formed within the last `in_recentBars` bars.       |
//| The FIRST (left) pivot may be much older - full history is loaded. |
//|                                                                    |
//| Base indicators are computed manually (no handles):                |
//|   RSI, MACD(line), Momentum, Derivative, William Blau              |
//|                                                                    |
//| Results: corner label on chart + Journal + optional Alert.         |
//| Attach on the timeframe you want to scan.                          |
//+------------------------------------------------------------------+
#property copyright "DivWatch Scanner"
#property version   "1.00"
#property indicator_plots 0
#property indicator_chart_window

//--- base indicator choice
enum ENUM_SCAN_BASE { BASE_RSI, BASE_MACD, BASE_MOMENTUM, BASE_DERIVATIVE, BASE_BLAU };
input ENUM_SCAN_BASE in_baseType   = BASE_RSI;
input int            in_period1    = 14;   // first period (RSI/MACD fast/Blau slow...)
input int            in_period2    = 26;   // MACD slow period (for Blau: second EMA period)
input int            in_period3    = 1;    // Blau third EMA period
input int            in_depth      = 20;   // divergenceDepth (search of 2nd reference point)
input int            in_interval   = 10;   // findExtInterval (price<->indicator extremum match)
input bool           in_useHighLow = false; // false=Close prices, true=High/Low

//--- scan settings
input int            in_recentBars  = 10;   // right pivot must form within last N bars
input int            in_maxBars     = 5000; // max history bars loaded per symbol
input int            in_scanMinutes = 60;   // rescan interval (0 = only on init)
input bool           in_alertNew    = true; // alert when the found list changes

//--- extremum types
enum ENUM_SCAN_EXT { SCAN_NONE, SCAN_MIN, SCAN_MAX };

//--- linear history arrays (index 0 = oldest bar)
double g_high[], g_low[], g_close[], g_ind[];
int g_N = 0;
int g_foundCount = 0;

//--- dedup helpers (per right bar; type is always SCAN_MIN here)
int g_ddLeft[], g_ddCount = 0;

//--- results
string g_found[];
string g_lastList = "";

#define LABEL_NAME "DivWatchScannerLabel"

//+------------------------------------------------------------------+
//| RSI value from Wilder averages                                    |
//+------------------------------------------------------------------+
double CalcRSIValue(double avgGain, double avgLoss)
{
   if(avgLoss == 0.0) return 100.0;
   double rs = avgGain / avgLoss;
   return 100.0 - 100.0 / (1.0 + rs);
}

//+------------------------------------------------------------------+
//| Wilder RSI over linear close array                                |
//+------------------------------------------------------------------+
void CalcRSI(const double &close[], double &dst[], int period)
{
   int N = ArraySize(close);
   ArrayResize(dst, N);
   ArrayInitialize(dst, EMPTY_VALUE);
   if(period < 1) period = 1;
   if(N <= period + 1) return;

   double sumGain = 0.0, sumLoss = 0.0;
   for(int i = 1; i <= period; i++)
   {
      double chg = close[i] - close[i-1];
      sumGain += (chg > 0.0) ? chg : 0.0;
      sumLoss += (chg < 0.0) ? -chg : 0.0;
   }
   double avgGain = sumGain / period;
   double avgLoss = sumLoss / period;
   dst[period] = CalcRSIValue(avgGain, avgLoss);

   for(int i = period + 1; i < N; i++)
   {
      double chg = close[i] - close[i-1];
      double gain = (chg > 0.0) ? chg : 0.0;
      double loss = (chg < 0.0) ? -chg : 0.0;
      avgGain = (avgGain * (period - 1) + gain) / period;
      avgLoss = (avgLoss * (period - 1) + loss) / period;
      dst[i] = CalcRSIValue(avgGain, avgLoss);
   }
}

//+------------------------------------------------------------------+
//| EMA over linear array, seeded at oldest bar (like MT4 iMA)        |
//+------------------------------------------------------------------+
void CalcEMA(const double &src[], double &dst[], int period)
{
   int N = ArraySize(src);
   ArrayResize(dst, N);
   if(period < 1) period = 1;
   double k = 2.0 / (period + 1.0);
   dst[0] = src[0];
   for(int i = 1; i < N; i++)
      dst[i] = src[i] * k + dst[i-1] * (1.0 - k);
}

//+------------------------------------------------------------------+
//| Build base indicator values (linear) from the input periods       |
//+------------------------------------------------------------------+
void BuildBaseIndicator()
{
   int N = g_N;
   int period1 = in_period1;
   if(period1 < 1) period1 = 1;

   if(in_baseType == BASE_RSI)
   {
      CalcRSI(g_close, g_ind, period1);
      return;
   }

   if(in_baseType == BASE_MOMENTUM)
   {
      ArrayResize(g_ind, N);
      ArrayInitialize(g_ind, EMPTY_VALUE);
      for(int i = period1; i < N; i++)
         g_ind[i] = g_close[i] - g_close[i-period1];
      return;
   }

   if(in_baseType == BASE_DERIVATIVE)
   {
      ArrayResize(g_ind, N);
      ArrayInitialize(g_ind, EMPTY_VALUE);
      for(int i = period1; i < N; i++)
         g_ind[i] = 100.0 * (g_close[i] - g_close[i-period1]) / period1;
      return;
   }

   if(in_baseType == BASE_MACD)
   {
      double ema1[], ema2[];
      CalcEMA(g_close, ema1, period1);
      CalcEMA(g_close, ema2, in_period2);
      ArrayResize(g_ind, N);
      for(int i = 0; i < N; i++)
         g_ind[i] = ema1[i] - ema2[i];
      return;
   }

   if(in_baseType == BASE_BLAU)
   {
      // temp = EMA(period2) - EMA(period1); ind = EMA(temp, period3)
      double ema1[], ema2[], temp[];
      CalcEMA(g_close, ema1, period1);
      CalcEMA(g_close, ema2, in_period2);
      ArrayResize(temp, N);
      for(int i = 0; i < N; i++)
         temp[i] = ema2[i] - ema1[i];
      CalcEMA(temp, g_ind, in_period3);
      return;
   }
}

//+------------------------------------------------------------------+
//| Extremum type of bar b in a linear array                          |
//| (newer neighbor = b+1, older neighbor = b-1)                      |
//+------------------------------------------------------------------+
int ExtremumAt(const double &buf[], int b)
{
   int N = ArraySize(buf);
   if(b < 1 || b + 1 >= N) return SCAN_NONE;
   double newer = buf[b+1];
   double cur   = buf[b];
   double older = buf[b-1];
   if(cur == EMPTY_VALUE || newer == EMPTY_VALUE || older == EMPTY_VALUE)
      return SCAN_NONE;
   if(cur < newer && cur < older) return SCAN_MIN;
   if(cur > newer && cur > older) return SCAN_MAX;
   return SCAN_NONE;
}

//+------------------------------------------------------------------+
//| Market price at bar b for extremum type t                         |
//+------------------------------------------------------------------+
double MarketPrice(int b, int t)
{
   if(!in_useHighLow) return g_close[b];
   if(t == SCAN_MAX) return g_high[b];
   return g_low[b];
}

//+------------------------------------------------------------------+
//| Price extremum type at bar b                                      |
//+------------------------------------------------------------------+
int PriceExtremumAt(int b)
{
   if(!in_useHighLow) return ExtremumAt(g_close, b);
   if(ExtremumAt(g_high, b) == SCAN_MAX) return SCAN_MAX;
   if(ExtremumAt(g_low, b) == SCAN_MIN) return SCAN_MIN;
   return SCAN_NONE;
}

//+------------------------------------------------------------------+
//| Find nearest older price extremum of type t within interval       |
//+------------------------------------------------------------------+
int FindPriceExtNear(int b, int t, int interval)
{
   for(int j = b - 1; j >= b - interval && j >= 1; j--)
      if(PriceExtremumAt(j) == t) return j;
   return -1;
}

//+------------------------------------------------------------------+
//| Find nearest older indicator extremum of type t within interval   |
//+------------------------------------------------------------------+
int FindIndExtNear(int b, int t, int interval)
{
   for(int j = b - 1; j >= b - interval && j >= 1; j--)
      if(ExtremumAt(g_ind, j) == t) return j;
   return -1;
}

//+------------------------------------------------------------------+
//| Does the straight line between bars l and r get broken?           |
//+------------------------------------------------------------------+
bool LineBreak(const double &buf[], int r, int l, int t)
{
   if(r <= l) return true;
   double vr = buf[r], vl = buf[l];
   if(vr == EMPTY_VALUE || vl == EMPTY_VALUE) return true;
   double k = (vl - vr) / (double)(l - r);
   double b = vr - k * r;
   for(int i = l + 1; i < r; i++)
   {
      double v = buf[i];
      if(v == EMPTY_VALUE) continue;
      double lineVal = k * i + b;
      if(t == SCAN_MAX && lineVal < v) return true;
      if(t == SCAN_MIN && lineVal > v) return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Price line break (uses close or high/low depending on settings)   |
//+------------------------------------------------------------------+
bool PriceLineBreak(int r, int l, int t)
{
   if(!in_useHighLow) return LineBreak(g_close, r, l, t);
   if(t == SCAN_MAX) return LineBreak(g_high, r, l, t);
   return LineBreak(g_low, r, l, t);
}

//+------------------------------------------------------------------+
//| Check divergence existence between right and left reference pairs |
//+------------------------------------------------------------------+
bool IsDivergence(int rInd, int rPrice, int lInd, int lPrice, int t)
{
   // same reference bars reuse is not a real divergence
   if(lInd == rInd || lPrice == rPrice) return false;

   double indR = g_ind[rInd];
   double indL = g_ind[lInd];
   double prR  = MarketPrice(rPrice, t);
   double prL  = MarketPrice(lPrice, t);

   // same-direction movement => no divergence
   if((indR > indL && prR > prL) || (indR < indL && prR < prL))
      return false;

   // no intermediate value may cross the divergence line
   if(LineBreak(g_ind, rInd, lInd, t)) return false;
   if(PriceLineBreak(rPrice, lPrice, t)) return false;

   return true;
}

//+------------------------------------------------------------------+
//| Search left (older) reference pair within divergence depth        |
//| Only bullish (SCAN_MIN) divergences are counted                   |
//+------------------------------------------------------------------+
void SearchLeftBull(int rInd, int rPrice, int depth, int interval)
{
   int start = (int)MathMax(rInd, rPrice) - 1;
   int last  = start - depth + 1;
   if(last < 2) last = 2;

   for(int l = start; l >= last; l--)
   {
      int lInd = -1, lPrice = -1;
      int tl = ExtremumAt(g_ind, l);
      if(tl == SCAN_MIN)
      {
         lInd = l;
         lPrice = FindPriceExtNear(l, SCAN_MIN, interval);
         if(lPrice < 0) continue;
      }
      else
      {
         int tp = PriceExtremumAt(l);
         if(tp != SCAN_MIN) continue;
         lPrice = l;
         lInd = FindIndExtNear(l, SCAN_MIN, interval);
         if(lInd < 0) continue;
      }

      // dedup: same left bar already evaluated for this right bar
      bool dup = false;
      for(int d = 0; d < g_ddCount; d++)
         if(g_ddLeft[d] == l) { dup = true; break; }
      if(dup) continue;
      g_ddLeft[g_ddCount] = l;
      g_ddCount++;

      if(!IsDivergence(rInd, rPrice, lInd, lPrice, SCAN_MIN))
         continue;

      g_foundCount++;
   }
}

//+------------------------------------------------------------------+
//| Scan one symbol: bullish divergence with right pivot recent       |
//+------------------------------------------------------------------+
bool ScanSymbol(string symbol)
{
   g_foundCount = 0;

   if(!SymbolSelect(symbol, true)) return false;

   int available = Bars(symbol, _Period);
   int count = available;
   if(count > in_maxBars) count = in_maxBars;
   if(count < 100) return false;

   MqlRates rates[];
   if(CopyRates(symbol, _Period, 0, count, rates) != count) return false;

   int N = ArraySize(rates);
   if(N < 100) return false;
   g_N = N;
   ArrayResize(g_high, N);
   ArrayResize(g_low, N);
   ArrayResize(g_close, N);
   for(int i = 0; i < N; i++)
   {
      g_high[i]  = rates[i].high;
      g_low[i]   = rates[i].low;
      g_close[i] = rates[i].close;
   }

   BuildBaseIndicator();
   ArrayResize(g_ddLeft, in_depth * 2 + 10);

   // only the last in_recentBars bars can hold the SECOND (right) pivot;
   // r <= N-2 so the pivot is confirmed by a newer bar
   int startR = (int)MathMax(2, N - in_recentBars);
   int endR   = N - 2;

   for(int r = startR; r <= endR; r++)
   {
      g_ddCount = 0;

      // attempt 1: indicator-led right extremum (bullish = MIN)
      int t = ExtremumAt(g_ind, r);
      if(t == SCAN_MIN)
      {
         int rPrice = FindPriceExtNear(r, SCAN_MIN, in_interval);
         if(rPrice >= 0)
            SearchLeftBull(r, rPrice, in_depth, in_interval);
      }

      // attempt 2: price-led right extremum (bullish = MIN)
      int tp = PriceExtremumAt(r);
      if(tp == SCAN_MIN)
      {
         int rInd = FindIndExtNear(r, SCAN_MIN, in_interval);
         if(rInd >= 0)
            SearchLeftBull(rInd, r, in_depth, in_interval);
      }
   }

   return (g_foundCount > 0);
}

//+------------------------------------------------------------------+
//| Join found symbols into one string                                |
//+------------------------------------------------------------------+
string JoinFound()
{
   string s = "";
   int n = ArraySize(g_found);
   for(int i = 0; i < n; i++)
   {
      if(i > 0) s += ", ";
      s += g_found[i];
   }
   return s;
}

//+------------------------------------------------------------------+
//| Create the result label                                           |
//+------------------------------------------------------------------+
void CreateLabel()
{
   ObjectCreate(0, LABEL_NAME, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, LABEL_NAME, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, LABEL_NAME, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, LABEL_NAME, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, LABEL_NAME, OBJPROP_YDISTANCE, 10);
   ObjectSetInteger(0, LABEL_NAME, OBJPROP_FONTSIZE, 9);
   ObjectSetInteger(0, LABEL_NAME, OBJPROP_COLOR, clrYellow);
   ObjectSetString(0, LABEL_NAME, OBJPROP_TEXT, "Scanning...");
}

//+------------------------------------------------------------------+
//| Update the result label                                           |
//+------------------------------------------------------------------+
void UpdateLabel()
{
   string txt = "Bullish divergence (2nd pivot in last " +
                IntegerToString(in_recentBars) + " bars):\n";
   int n = ArraySize(g_found);
   if(n == 0)
   {
      txt += "NONE";
   }
   else
   {
      int show = (n > 15) ? 15 : n;
      for(int i = 0; i < show; i++)
      {
         if(i > 0) txt += ", ";
         txt += g_found[i];
      }
      if(n > 15) txt += " ...";
      txt += "\nTotal: " + IntegerToString(n);
   }
   ObjectSetString(0, LABEL_NAME, OBJPROP_TEXT, txt);
}

//+------------------------------------------------------------------+
//| Scan every symbol in Market Watch                                 |
//+------------------------------------------------------------------+
void ScanAll()
{
   ArrayResize(g_found, 0);

   int total = SymbolsTotal(true);   // selected symbols = Market Watch
   for(int i = 0; i < total; i++)
   {
      string sym = SymbolName(i, true);
      if(ScanSymbol(sym))
      {
         int n = ArraySize(g_found);
         ArrayResize(g_found, n + 1);
         g_found[n] = sym;
      }
   }

   UpdateLabel();

   string list = JoinFound();
   Print("DivWatchScanner: symbols with bullish divergence (2nd pivot in last ",
         in_recentBars, " bars): ", (ArraySize(g_found) > 0 ? list : "NONE"));

   if(in_alertNew && list != g_lastList)
   {
      if(list != "")
         Alert("DivWatchScanner: bullish divergence -> ", list);
      g_lastList = list;
   }
}

//+------------------------------------------------------------------+
//| Initialization                                                    |
//+------------------------------------------------------------------+
int OnInit()
{
   CreateLabel();
   if(in_scanMinutes > 0)
      EventSetTimer(in_scanMinutes * 60);
   ScanAll();
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Deinitialization                                                  |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   EventKillTimer();
   ObjectDelete(0, LABEL_NAME);
}

//+------------------------------------------------------------------+
//| Timer: periodic watchlist rescan                                  |
//+------------------------------------------------------------------+
void OnTimer()
{
   ScanAll();
}

//+------------------------------------------------------------------+
//| Custom indicator iteration function (scanning runs on init/timer) |
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
{
   return rates_total;
}
