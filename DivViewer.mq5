//+------------------------------------------------------------------+
//|  DivViewer.mq5                                                   |
//|  MQL4 -> MQL5 port (merged & improved edition)                   |
//|  Original: Scriptong, http://advancetools.net, v1.18             |
//|  Based on three independent conversions, with fixes:             |
//|   - batch CopyBuffer architecture (fast)                         |
//|   - correct GetRecalcIndex (no full recalc on every tick)        |
//|   - ChartWindowFind() no-arg for own subwindow (valid MQL5)      |
//|   - INDICATOR_DIGITS = _Digits (not hardcoded)                   |
//|   - Stochastic price field = STO_CLOSECLOSE (matches MQL4 orig.) |
//|   - OBJPROP_RAY_RIGHT (valid MQL5 object property)               |
//|   - OnTimer recalculates even without ticks (closed market)      |
//|   - William Blau EMAs computed manually from price (MT5 iMA      |
//|     returns EMPTY_VALUE until `period` bars exist)               |
//|   - Tolerant data loading + one-time Journal diagnostics         |
//|   - i_presetMode: Off=own values, Auto=standard, or user-chosen    |
//|     Short/Medium/Long timeframe presets per base indicator type    |
//|   - Divergence types selectable: RD (regular/reversal),          |
//|     ED (exaggerated, ~equal price extreme), HD (hidden/          |
//|     continuation). Each has bullish + bearish variants.          |
//|   - William Blau default periods fixed (was 8000): Blau's        |
//|     published defaults r=20, s=5, u=3                            |
//+------------------------------------------------------------------+
#property copyright "Scriptong"
#property link      "http://advancetools.net"
#property description "Displaying of the divergence based on the testimony of various indicators."
#property version     "1.18"
#property indicator_separate_window
#property indicator_buffers 2
#property indicator_plots   1

#property indicator_type1   DRAW_LINE
#property indicator_color1  clrDodgerBlue
#property indicator_width1  1
#property indicator_label1  "Divergence"
#property indicator_level1  0.0

//--- Enums (identical to MQL4 version)
enum ENUM_YESNO { NO, YES };
enum ENUM_ONOFF { OFF, ON };
enum ENUM_INDICATOR_TYPE
{
   RSI, MACD, MOMENTUM, RVI, STOCHASTIC, CCI, StdDev, DERIVATIVE, WILLIAM_BLAU, CUSTOM
};
enum ENUM_EXTREMUM_TYPE { EXTREMUM_TYPE_NONE, EXTREMUM_TYPE_MIN, EXTREMUM_TYPE_MAX };
enum ENUM_MARKET_APPLIED_PRICE { MARKET_APPLIED_PRICE_CLOSE, MARKET_APPLIED_PRICE_HIGHLOW };
enum ENUM_PRICE_TYPE { PRICE_TYPE_INDICATOR, PRICE_TYPE_MARKET };
enum ENUM_CUSTOM_PARAM_CNT
{
   PARAM_CNT_0, PARAM_CNT_1, PARAM_CNT_2, PARAM_CNT_3, PARAM_CNT_4,
   PARAM_CNT_5, PARAM_CNT_6, PARAM_CNT_7, PARAM_CNT_8, PARAM_CNT_9,
   PARAM_CNT_10, PARAM_CNT_11, PARAM_CNT_12, PARAM_CNT_13, PARAM_CNT_14,
   PARAM_CNT_15, PARAM_CNT_16, PARAM_CNT_17, PARAM_CNT_18, PARAM_CNT_19, PARAM_CNT_20
};

//--- Preset modes for base indicator periods
enum ENUM_PRESET_MODE { PRESET_OFF, PRESET_AUTO, PRESET_SHORT, PRESET_MEDIUM, PRESET_LONG };

//--- Inputs (identical to MQL4 version)
input ENUM_INDICATOR_TYPE       i_indicatorType       = WILLIAM_BLAU;
input ENUM_PRESET_MODE          i_presetMode          = PRESET_AUTO; // Off=my values | Auto=standard | Short/Medium/Long=timeframe presets
input int                       i_divergenceDepth     = 20;

input string                    i_string1             = "The base indicator parameters";
input int                       i_barsPeriod1         = 20;
input int                       i_barsPeriod2         = 5;
input int                       i_barsPeriod3         = 3;
input ENUM_APPLIED_PRICE        i_indAppliedPrice     = PRICE_CLOSE;
input ENUM_MA_METHOD            i_indMAMethod         = MODE_EMA;

input string                    i_string2             = "Price extremum parameters";
input int                       i_findExtInterval     = 10;
input ENUM_MARKET_APPLIED_PRICE i_marketAppliedPrice  = MARKET_APPLIED_PRICE_CLOSE;
input double                    i_priceEqualPct       = 0.5;  // % tolerance for 'roughly equal' price extremes (ED)
input double                    i_indEqualEps         = 0.5;  // tolerance for 'roughly equal' indicator extremes

input string                    i_string3             = "Custom indicator";
input string                    i_customName          = "Sentiment_Line";
input int                       i_customBuffer        = 0;
input ENUM_CUSTOM_PARAM_CNT     i_customParamCnt      = PARAM_CNT_3;
input double                    i_customParam1        = 13.0;
input double                    i_customParam2        = 1.0;
input double                    i_customParam3        = 0.0;
input double                    i_customParam4        = 0.0;
input double                    i_customParam5        = 0.0;
input double                    i_customParam6        = 0.0;
input double                    i_customParam7        = 0.0;
input double                    i_customParam8        = 0.0;
input double                    i_customParam9        = 0.0;
input double                    i_customParam10       = 0.0;
input double                    i_customParam11       = 0.0;
input double                    i_customParam12       = 0.0;
input double                    i_customParam13       = 0.0;
input double                    i_customParam14       = 0.0;
input double                    i_customParam15       = 0.0;
input double                    i_customParam16       = 0.0;
input double                    i_customParam17       = 0.0;
input double                    i_customParam18       = 0.0;
input double                    i_customParam19       = 0.0;
input double                    i_customParam20       = 0.0;

input string                    i_string4             = "Filters";
input ENUM_ONOFF                i_useCoincidenceCharts = OFF;
input ENUM_ONOFF                i_excludeOverlaps     = OFF;

input string                    i_string5             = "Parameters of displaying";
input ENUM_YESNO                i_isAlert             = YES;
input ENUM_YESNO                i_isPush              = YES;

input string                    i_string4_1           = "Regular divergence (RD) - reversal";
input ENUM_YESNO                i_showRD              = YES;
input color                     i_bullsDivAColor      = clrBlue;    // RD bullish
input color                     i_bearsDivAColor      = clrRed;     // RD bearish

input string                    i_string4_2           = "Exaggerated divergence (ED)";
input ENUM_YESNO                i_showED              = YES;
input color                     i_bullsDivBColor      = clrDodgerBlue; // ED bullish
input color                     i_bearsDivBColor      = clrMaroon;  // ED bearish

input string                    i_string4_4           = "Hidden divergence (HD) - continuation";
input ENUM_YESNO                i_showHD              = YES;
input color                     i_bullsDivHColor      = clrYellowGreen; // HD bullish
input color                     i_bearsDivHColor      = clrIndigo;     // HD bearish

input int                       i_indBarsCount        = 10000;

//--- Indicator buffers (kept series-indexed like the MQL4 original)
double g_indValues[];
double g_tempBuffer[];

//--- Globals
bool     g_activate          = false;
int      g_indSubWindow      = -1;
datetime g_lastDivergenceTime = 0;
string   g_indName           = "";
string   g_tfName            = "";

//--- Market data copies (series-indexed: [0] = current bar)
datetime p_time[];
double   p_open[], p_high[], p_low[], p_close[];
int      g_loaded = 0;
int      g_lastRates = 0;
int      w_period1 = 0, w_period2 = 0, w_period3 = 0;   // working periods (inputs or auto preset)

//--- Handles
int g_hMain   = INVALID_HANDLE;
int g_hMA1    = INVALID_HANDLE;
int g_hMA2    = INVALID_HANDLE;
int g_hCustom = INVALID_HANDLE;

//--- Data copies from handles (series-indexed)
double g_baseBuf[];
double g_ema1[];
double g_ema2[];

#define PREFIX         "DIVVIEW_"
#define TITLE_CLASS_A  "RD"   // Regular divergence (class C maps here too)
#define TITLE_CLASS_B  "ED"   // Exaggerated divergence
#define TITLE_CLASS_C  "RD"   // oscillator-flat variant => regular
#define TITLE_CLASS_H  "HD"   // Hidden divergence

//+------------------------------------------------------------------+
//| Set working periods                                               |
//+------------------------------------------------------------------+
void SetPeriods(int p1, int p2, int p3)
{
   w_period1 = p1;
   w_period2 = p2;
   w_period3 = p3;
}

//+------------------------------------------------------------------+
//| Apply preset periods for the selected base type and mode          |
//| PRESET_AUTO = standard (medium-term) presets                      |
//| Short = faster/more sensitive, Long = slower/smoother             |
//| DERIVATIVE and CUSTOM keep the user's own values                  |
//| WILLIAM_BLAU medium uses Blau's published defaults r=20,s=5,u=3   |
//+------------------------------------------------------------------+
void ApplyPreset()
{
   int mode = (i_presetMode == PRESET_AUTO) ? PRESET_MEDIUM : (int)i_presetMode;

   switch(i_indicatorType)
   {
      case RSI:
         if(mode == PRESET_SHORT)      SetPeriods(7, 1, 1);
         else if(mode == PRESET_LONG)  SetPeriods(28, 1, 1);
         else                          SetPeriods(14, 1, 1);
         break;
      case MACD:
         if(mode == PRESET_SHORT)      SetPeriods(6, 13, 5);
         else if(mode == PRESET_LONG)  SetPeriods(24, 52, 18);
         else                          SetPeriods(12, 26, 9);
         break;
      case MOMENTUM:
         if(mode == PRESET_SHORT)      SetPeriods(5, 1, 1);
         else if(mode == PRESET_LONG)  SetPeriods(20, 1, 1);
         else                          SetPeriods(10, 1, 1);
         break;
      case RVI:
         if(mode == PRESET_SHORT)      SetPeriods(7, 1, 1);
         else if(mode == PRESET_LONG)  SetPeriods(28, 1, 1);
         else                          SetPeriods(14, 1, 1);
         break;
      case STOCHASTIC:
         if(mode == PRESET_SHORT)      SetPeriods(3, 3, 3);
         else if(mode == PRESET_LONG)  SetPeriods(10, 3, 3);
         else                          SetPeriods(5, 3, 3);
         break;
      case CCI:
         if(mode == PRESET_SHORT)      SetPeriods(10, 1, 1);
         else if(mode == PRESET_LONG)  SetPeriods(40, 1, 1);
         else                          SetPeriods(20, 1, 1);
         break;
      case StdDev:
         if(mode == PRESET_SHORT)      SetPeriods(10, 1, 1);
         else if(mode == PRESET_LONG)  SetPeriods(40, 1, 1);
         else                          SetPeriods(20, 1, 1);
         break;
      case WILLIAM_BLAU:
         if(mode == PRESET_SHORT)      SetPeriods(10, 2, 1);
         else if(mode == PRESET_LONG)  SetPeriods(40, 10, 6);
         else                          SetPeriods(20, 5, 3);
         break;
      default: break;
   }
}

//+------------------------------------------------------------------+
//| Initialization                                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   g_activate = false;

   w_period1 = i_barsPeriod1;
   w_period2 = i_barsPeriod2;
   w_period3 = i_barsPeriod3;
   if(i_presetMode != PRESET_OFF) ApplyPreset();

   if(!IsTuningParametersCorrect()) return INIT_FAILED;
   if(!BuffersBind())               return INIT_FAILED;
   if(!CreateHandles())             return INIT_FAILED;

   ArraySetAsSeries(p_time,   true);
   ArraySetAsSeries(p_open,   true);
   ArraySetAsSeries(p_high,   true);
   ArraySetAsSeries(p_low,    true);
   ArraySetAsSeries(p_close,  true);
   ArraySetAsSeries(g_baseBuf,true);
   ArraySetAsSeries(g_ema1,   true);
   ArraySetAsSeries(g_ema2,   true);

   g_tfName = GetCurrentTFName();
   g_indSubWindow = -1;
   g_lastDivergenceTime = 0;
   g_loaded = 0;
   g_lastRates = 0;
   g_activate = true;

   EventSetTimer(1);   // recalculate every second, even when the market is closed (no ticks)
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Deinitialization                                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   EventKillTimer();
   DeleteAllObjects();

   if(g_hMain   != INVALID_HANDLE) IndicatorRelease(g_hMain);
   if(g_hMA1    != INVALID_HANDLE) IndicatorRelease(g_hMA1);
   if(g_hMA2    != INVALID_HANDLE) IndicatorRelease(g_hMA2);
   if(g_hCustom != INVALID_HANDLE) IndicatorRelease(g_hCustom);
}

//+------------------------------------------------------------------+
//| Checking the correctness of input parameters                     |
//+------------------------------------------------------------------+
bool IsTuningParametersCorrect()
{
   string name = MQLInfoString(MQL_PROGRAM_NAME);

   if(i_divergenceDepth < 1)
   {
      Alert(name, ": depth of second reference point search should be 1 or more bars. The indicator is turned off.");
      return false;
   }
   if(w_period1 < 1)
   {
      Alert(name, ": the first amount of bars for calculating the indicator values is less than 1. The indicator is turned off.");
      return false;
   }
   if(w_period2 < 1)
   {
      Alert(name, ": the second amount of bars for calculating the indicator values is less than 1. The indicator is turned off.");
      return false;
   }
   if(w_period3 < 1)
   {
      Alert(name, ": the third amount of bars for calculating the indicator values is less than 1. The indicator is turned off.");
      return false;
   }
   if(i_findExtInterval < 1)
   {
      Alert(name, ": the interval of price extremum search must be greater than zero bars. The indicator is turned off.");
      return false;
   }
   return true;
}

//+------------------------------------------------------------------+
//| Current timeframe name                                           |
//+------------------------------------------------------------------+
string GetCurrentTFName()
{
   switch(_Period)
   {
      case PERIOD_M1:  return "M1";
      case PERIOD_M2:  return "M2";
      case PERIOD_M3:  return "M3";
      case PERIOD_M4:  return "M4";
      case PERIOD_M5:  return "M5";
      case PERIOD_M6:  return "M6";
      case PERIOD_M10: return "M10";
      case PERIOD_M12: return "M12";
      case PERIOD_M15: return "M15";
      case PERIOD_M20: return "M20";
      case PERIOD_M30: return "M30";
      case PERIOD_H1:  return "H1";
      case PERIOD_H2:  return "H2";
      case PERIOD_H3:  return "H3";
      case PERIOD_H4:  return "H4";
      case PERIOD_H6:  return "H6";
      case PERIOD_H8:  return "H8";
      case PERIOD_H12: return "H12";
      case PERIOD_D1:  return "D1";
      case PERIOD_W1:  return "W1";
      case PERIOD_MN1: return "MN1";
   }
   return "U/D";
}

//+------------------------------------------------------------------+
//| Binding buffers                                                  |
//+------------------------------------------------------------------+
bool BuffersBind()
{
   if(!SetIndexBuffer(0, g_indValues, INDICATOR_DATA))
      return false;
   if(!SetIndexBuffer(1, g_tempBuffer, INDICATOR_CALCULATIONS))
      return false;

   ArraySetAsSeries(g_indValues,  true);
   ArraySetAsSeries(g_tempBuffer, true);

   PlotIndexSetDouble(0,  PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetInteger(0, PLOT_DRAW_TYPE,   DRAW_LINE);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR,  clrDodgerBlue);
   PlotIndexSetInteger(0, PLOT_LINE_WIDTH,  1);

   g_indName = "DivViewer at " + GetBaseIndicatorName() + IntegerToString(GetTickCount());
   IndicatorSetString(INDICATOR_SHORTNAME, g_indName);
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);

   return true;
}

//+------------------------------------------------------------------+
//| Name of the base indicator                                       |
//+------------------------------------------------------------------+
string GetBaseIndicatorName()
{
   if(i_indicatorType == CUSTOM)
      return i_customName + " (" + DoubleToString(i_customParam1, 1) + ", " +
             DoubleToString(i_customParam2, 1) + ", " +
             DoubleToString(i_customParam3, 1) + ") ";

   return EnumToString(i_indicatorType) + " (" + IntegerToString(w_period1) + ", " +
          IntegerToString(w_period2) + ", " + IntegerToString(w_period3) + ") ";
}

//+------------------------------------------------------------------+
//| Creating indicator handles                                       |
//+------------------------------------------------------------------+
bool CreateHandles()
{
   ENUM_TIMEFRAMES tf = _Period;

   switch(i_indicatorType)
   {
      case RSI:
         g_hMain = iRSI(_Symbol, tf, w_period1, i_indAppliedPrice);
         break;
      case MACD:
         g_hMain = iMACD(_Symbol, tf, w_period1, w_period2, 1, i_indAppliedPrice);
         break;
      case MOMENTUM:
         g_hMain = iMomentum(_Symbol, tf, w_period1, i_indAppliedPrice);
         break;
      case RVI:
         g_hMain = iRVI(_Symbol, tf, w_period1);
         break;
      case STOCHASTIC:
         // MQL4 original passed price field = 1 (Close/Close)
         g_hMain = iStochastic(_Symbol, tf, w_period1, w_period2, w_period3,
                               i_indMAMethod, STO_CLOSECLOSE);
         break;
      case CCI:
         g_hMain = iCCI(_Symbol, tf, w_period1, i_indAppliedPrice);
         break;
      case StdDev:
         g_hMain = iStdDev(_Symbol, tf, w_period1, 0, i_indMAMethod, i_indAppliedPrice);
         break;
      case DERIVATIVE:
         // calculated manually
         break;
      case WILLIAM_BLAU:
         // EMAs are calculated manually from price in CalculateValues.
         // MT5 iMA returns EMPTY_VALUE until `period` bars exist, which
         // breaks the default period 8000 on charts with fewer bars.
         break;
      case CUSTOM:
         g_hCustom = CreateCustomHandle();
         if(g_hCustom == INVALID_HANDLE) return false;
         break;
   }

   if(i_indicatorType != DERIVATIVE &&
      i_indicatorType != WILLIAM_BLAU &&
      i_indicatorType != CUSTOM &&
      g_hMain == INVALID_HANDLE)
   {
      Print("DivViewer: cannot create base indicator handle, type=", EnumToString(i_indicatorType),
            " error=", GetLastError(), " period1=", w_period1, " tf=", tf);
      return false;
   }

   return true;
}

//+------------------------------------------------------------------+
//| Custom indicator handle                                          |
//+------------------------------------------------------------------+
int CreateCustomHandle()
{
   ENUM_TIMEFRAMES tf = _Period;

   switch(i_customParamCnt)
   {
      case PARAM_CNT_0:  return iCustom(_Symbol, tf, i_customName);
      case PARAM_CNT_1:  return iCustom(_Symbol, tf, i_customName, i_customParam1);
      case PARAM_CNT_2:  return iCustom(_Symbol, tf, i_customName, i_customParam1, i_customParam2);
      case PARAM_CNT_3:  return iCustom(_Symbol, tf, i_customName, i_customParam1, i_customParam2, i_customParam3);
      case PARAM_CNT_4:  return iCustom(_Symbol, tf, i_customName, i_customParam1, i_customParam2, i_customParam3, i_customParam4);
      case PARAM_CNT_5:  return iCustom(_Symbol, tf, i_customName, i_customParam1, i_customParam2, i_customParam3, i_customParam4, i_customParam5);
      case PARAM_CNT_6:  return iCustom(_Symbol, tf, i_customName, i_customParam1, i_customParam2, i_customParam3, i_customParam4, i_customParam5, i_customParam6);
      case PARAM_CNT_7:  return iCustom(_Symbol, tf, i_customName, i_customParam1, i_customParam2, i_customParam3, i_customParam4, i_customParam5, i_customParam6, i_customParam7);
      case PARAM_CNT_8:  return iCustom(_Symbol, tf, i_customName, i_customParam1, i_customParam2, i_customParam3, i_customParam4, i_customParam5, i_customParam6, i_customParam7, i_customParam8);
      case PARAM_CNT_9:  return iCustom(_Symbol, tf, i_customName, i_customParam1, i_customParam2, i_customParam3, i_customParam4, i_customParam5, i_customParam6, i_customParam7, i_customParam8, i_customParam9);
      case PARAM_CNT_10: return iCustom(_Symbol, tf, i_customName, i_customParam1, i_customParam2, i_customParam3, i_customParam4, i_customParam5, i_customParam6, i_customParam7, i_customParam8, i_customParam9, i_customParam10);
      case PARAM_CNT_11: return iCustom(_Symbol, tf, i_customName, i_customParam1, i_customParam2, i_customParam3, i_customParam4, i_customParam5, i_customParam6, i_customParam7, i_customParam8, i_customParam9, i_customParam10, i_customParam11);
      case PARAM_CNT_12: return iCustom(_Symbol, tf, i_customName, i_customParam1, i_customParam2, i_customParam3, i_customParam4, i_customParam5, i_customParam6, i_customParam7, i_customParam8, i_customParam9, i_customParam10, i_customParam11, i_customParam12);
      case PARAM_CNT_13: return iCustom(_Symbol, tf, i_customName, i_customParam1, i_customParam2, i_customParam3, i_customParam4, i_customParam5, i_customParam6, i_customParam7, i_customParam8, i_customParam9, i_customParam10, i_customParam11, i_customParam12, i_customParam13);
      case PARAM_CNT_14: return iCustom(_Symbol, tf, i_customName, i_customParam1, i_customParam2, i_customParam3, i_customParam4, i_customParam5, i_customParam6, i_customParam7, i_customParam8, i_customParam9, i_customParam10, i_customParam11, i_customParam12, i_customParam13, i_customParam14);
      case PARAM_CNT_15: return iCustom(_Symbol, tf, i_customName, i_customParam1, i_customParam2, i_customParam3, i_customParam4, i_customParam5, i_customParam6, i_customParam7, i_customParam8, i_customParam9, i_customParam10, i_customParam11, i_customParam12, i_customParam13, i_customParam14, i_customParam15);
      case PARAM_CNT_16: return iCustom(_Symbol, tf, i_customName, i_customParam1, i_customParam2, i_customParam3, i_customParam4, i_customParam5, i_customParam6, i_customParam7, i_customParam8, i_customParam9, i_customParam10, i_customParam11, i_customParam12, i_customParam13, i_customParam14, i_customParam15, i_customParam16);
      case PARAM_CNT_17: return iCustom(_Symbol, tf, i_customName, i_customParam1, i_customParam2, i_customParam3, i_customParam4, i_customParam5, i_customParam6, i_customParam7, i_customParam8, i_customParam9, i_customParam10, i_customParam11, i_customParam12, i_customParam13, i_customParam14, i_customParam15, i_customParam16, i_customParam17);
      case PARAM_CNT_18: return iCustom(_Symbol, tf, i_customName, i_customParam1, i_customParam2, i_customParam3, i_customParam4, i_customParam5, i_customParam6, i_customParam7, i_customParam8, i_customParam9, i_customParam10, i_customParam11, i_customParam12, i_customParam13, i_customParam14, i_customParam15, i_customParam16, i_customParam17, i_customParam18);
      case PARAM_CNT_19: return iCustom(_Symbol, tf, i_customName, i_customParam1, i_customParam2, i_customParam3, i_customParam4, i_customParam5, i_customParam6, i_customParam7, i_customParam8, i_customParam9, i_customParam10, i_customParam11, i_customParam12, i_customParam13, i_customParam14, i_customParam15, i_customParam16, i_customParam17, i_customParam18, i_customParam19);
      case PARAM_CNT_20: return iCustom(_Symbol, tf, i_customName, i_customParam1, i_customParam2, i_customParam3, i_customParam4, i_customParam5, i_customParam6, i_customParam7, i_customParam8, i_customParam9, i_customParam10, i_customParam11, i_customParam12, i_customParam13, i_customParam14, i_customParam15, i_customParam16, i_customParam17, i_customParam18, i_customParam19, i_customParam20);
   }
   return INVALID_HANDLE;
}

//+------------------------------------------------------------------+
//| Delete all graphical objects of this indicator                   |
//+------------------------------------------------------------------+
void DeleteAllObjects()
{
   string prefix = PREFIX + IntegerToString(g_indSubWindow);
   int len = StringLen(prefix);
   for(int i = ObjectsTotal(0, -1, -1) - 1; i >= 0; i--)
   {
      string nm = ObjectName(0, i);
      if(StringSubstr(nm, 0, len) == prefix)
         ObjectDelete(0, nm);
   }
}

//+------------------------------------------------------------------+
//| Show trend line                                                  |
//+------------------------------------------------------------------+
void ShowTrendLine(int subWindow, datetime time1, double price1,
                   datetime time2, double price2, string toolTip, color clr)
{
   string name = PREFIX + IntegerToString(g_indSubWindow) + IntegerToString(subWindow) +
                 IntegerToString(time1) + IntegerToString(time2);

   if(ObjectFind(0, name) < 0)
   {
      if(!ObjectCreate(0, name, OBJ_TREND, subWindow, time1, price1, time2, price2))
         return;
      ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
      ObjectSetInteger(0, name, OBJPROP_BACK, false);
      ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
      ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetString(0, name, OBJPROP_TOOLTIP, toolTip);
      return;
   }

   ObjectMove(0, name, 0, time1, price1);
   ObjectMove(0, name, 1, time2, price2);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetString(0, name, OBJPROP_TOOLTIP, toolTip);
}

//+------------------------------------------------------------------+
//| Bar index to recalculate                                         |
//+------------------------------------------------------------------+
int GetRecalcIndex(int &total, const int ratesTotal, const int prevCalculated)
{
   total = ratesTotal - 1;

   if(i_indBarsCount > 0 && i_indBarsCount < total)
      total = (int)MathMin(i_indBarsCount, total);

   //--- Full recalculation only when history changed (same logic as MQL4 original).
   //--- prevCalculated equals the last returned rates_total, so on a quiet tick
   //--- (prevCalculated == ratesTotal) we must NOT recalculate everything.
   if(prevCalculated <= 0 || prevCalculated < ratesTotal - 1 || prevCalculated > ratesTotal)
   {
      InitializeBuffers();
      return total;
   }

   return (int)MathMin(ratesTotal - prevCalculated, total);
}

//+------------------------------------------------------------------+
//| Clear buffers                                                    |
//+------------------------------------------------------------------+
void InitializeBuffers()
{
   ArrayInitialize(g_indValues,  EMPTY_VALUE);
   ArrayInitialize(g_tempBuffer, EMPTY_VALUE);
}

//+------------------------------------------------------------------+
//| Load price data as series arrays                                 |
//+------------------------------------------------------------------+
bool LoadMarketData(int needBars)
{
   int avail = Bars(_Symbol, _Period);
   if(needBars > avail) needBars = avail;
   if(needBars < 3) return false;

   int t = CopyTime (_Symbol, _Period, 0, needBars, p_time);
   int o = CopyOpen (_Symbol, _Period, 0, needBars, p_open);
   int h = CopyHigh (_Symbol, _Period, 0, needBars, p_high);
   int l = CopyLow  (_Symbol, _Period, 0, needBars, p_low);
   int c = CopyClose(_Symbol, _Period, 0, needBars, p_close);

   if(t != needBars || o != needBars || h != needBars || l != needBars || c != needBars)
   {
      static bool reported = false;
      if(!reported)
      {
         Print("DivViewer: market data incomplete, need=", needBars,
               " got T=", t, " O=", o, " H=", h, " L=", l, " C=", c);
         reported = true;
      }
      return false;
   }

   ArraySetAsSeries(p_time,  true);
   ArraySetAsSeries(p_open,  true);
   ArraySetAsSeries(p_high,  true);
   ArraySetAsSeries(p_low,   true);
   ArraySetAsSeries(p_close, true);

   g_loaded = needBars;
   return true;
}

//+------------------------------------------------------------------+
//| Applied price at the specified bar                               |
//+------------------------------------------------------------------+
double GetPrice(int barIndex)
{
   barIndex = (int)MathMin(g_loaded - 1, barIndex);
   if(barIndex < 0) return 0.0;

   switch(i_indAppliedPrice)
   {
      case PRICE_CLOSE:    return p_close[barIndex];
      case PRICE_OPEN:     return p_open[barIndex];
      case PRICE_HIGH:     return p_high[barIndex];
      case PRICE_LOW:      return p_low[barIndex];
      case PRICE_MEDIAN:   return (p_high[barIndex] + p_low[barIndex]) / 2.0;
      case PRICE_TYPICAL:  return (p_high[barIndex] + p_low[barIndex] + p_close[barIndex]) / 3.0;
      case PRICE_WEIGHTED: return (p_high[barIndex] + p_low[barIndex] + 2.0 * p_close[barIndex]) / 4.0;
   }
   return 0.0;
}

//+------------------------------------------------------------------+
//| Market price at the specified bar                                |
//+------------------------------------------------------------------+
double GetMarketPrice(int barIndex, ENUM_EXTREMUM_TYPE extremumType)
{
   if(barIndex < 0 || barIndex >= g_loaded)
      return 0.0;

   if(i_marketAppliedPrice == MARKET_APPLIED_PRICE_CLOSE)
      return p_close[barIndex];

   if(extremumType == EXTREMUM_TYPE_MAX)
      return p_high[barIndex];

   return p_low[barIndex];
}

//+------------------------------------------------------------------+
//| Extremum type at the specified element of the array              |
//+------------------------------------------------------------------+
ENUM_EXTREMUM_TYPE GetBufferExtremum(int barIndex, int total, const double &buffer[])
{
   if(barIndex + 2 >= total || barIndex < 0)
      return EXTREMUM_TYPE_NONE;

   double valueRight  = buffer[barIndex];
   double valueCenter = buffer[barIndex + 1];
   double valueLeft   = buffer[barIndex + 2];

   if(valueRight == EMPTY_VALUE || valueCenter == EMPTY_VALUE || valueLeft == EMPTY_VALUE)
      return EXTREMUM_TYPE_NONE;
   if(!MathIsValidNumber(valueRight) || !MathIsValidNumber(valueCenter) || !MathIsValidNumber(valueLeft))
      return EXTREMUM_TYPE_NONE;

   if(valueCenter < valueRight && valueCenter < valueLeft)
      return EXTREMUM_TYPE_MIN;

   if(valueCenter > valueRight && valueCenter > valueLeft)
      return EXTREMUM_TYPE_MAX;

   return EXTREMUM_TYPE_NONE;
}

//+------------------------------------------------------------------+
//| Extremum of the market price at the specified bar                |
//+------------------------------------------------------------------+
ENUM_EXTREMUM_TYPE GetMarketExtremum(int barIndex, int total, ENUM_EXTREMUM_TYPE desiredExtremum)
{
   if(i_marketAppliedPrice == MARKET_APPLIED_PRICE_HIGHLOW)
   {
      if(desiredExtremum != EXTREMUM_TYPE_MIN &&
         GetBufferExtremum(barIndex, total, p_high) == EXTREMUM_TYPE_MAX)
         return EXTREMUM_TYPE_MAX;

      if(desiredExtremum != EXTREMUM_TYPE_MAX &&
         GetBufferExtremum(barIndex, total, p_low) == EXTREMUM_TYPE_MIN)
         return EXTREMUM_TYPE_MIN;

      return EXTREMUM_TYPE_NONE;
   }

   return GetBufferExtremum(barIndex, total, p_close);
}

//+------------------------------------------------------------------+
//| Coefficients K and B of the straight line                        |
//+------------------------------------------------------------------+
double GetBAndKKoefs(int x1, double y1, int x2, double y2, double &kKoef)
{
   if(x2 == x1)
      return EMPTY_VALUE;

   kKoef = (y2 - y1) / (x2 - x1);
   return y1 - kKoef * x1;
}

//+------------------------------------------------------------------+
//| Indicator or market price by price type                          |
//+------------------------------------------------------------------+
double GetIndOrMarketPrice(ENUM_EXTREMUM_TYPE extremumType, ENUM_PRICE_TYPE priceType, int barIndex)
{
   if(priceType == PRICE_TYPE_INDICATOR)
      return g_indValues[barIndex];

   return GetMarketPrice(barIndex, extremumType);
}

//+------------------------------------------------------------------+
//| Is the divergence line broken?                                   |
//+------------------------------------------------------------------+
bool IsDivLineBreak(ENUM_EXTREMUM_TYPE extremumType, ENUM_PRICE_TYPE priceType,
                    int leftBarIndex, int rightBarIndex)
{
   double kKoef;
   double bKoef = GetBAndKKoefs(rightBarIndex,
                                GetIndOrMarketPrice(extremumType, priceType, rightBarIndex),
                                leftBarIndex,
                                GetIndOrMarketPrice(extremumType, priceType, leftBarIndex),
                                kKoef);
   if(bKoef == EMPTY_VALUE)
      return true;

   for(int i = leftBarIndex - 1; i > rightBarIndex; i--)
   {
      double lineValue = kKoef * i + bKoef;
      double basePrice = GetIndOrMarketPrice(extremumType, priceType, i);

      if(extremumType == EXTREMUM_TYPE_MAX && lineValue < basePrice)
         return true;

      if(extremumType == EXTREMUM_TYPE_MIN && lineValue > basePrice)
         return true;
   }

   return false;
}

//+------------------------------------------------------------------+
//| Divergence class                                                 |
//+------------------------------------------------------------------+
string GetDivergenceType(double indRightValue, double indLeftValue,
                         double priceRightValue, double priceLeftValue,
                         ENUM_EXTREMUM_TYPE extType)
{
   //--- 'roughly equal' tolerances (used for ED and oscillator-flat RD)
   double priceTol = 0.0;
   double refPrice = MathMin(MathAbs(priceRightValue), MathAbs(priceLeftValue));
   if(refPrice > 0.0) priceTol = refPrice * i_priceEqualPct / 100.0;
   bool priceEqual = MathAbs(priceRightValue - priceLeftValue) <= priceTol;
   bool indEqual   = MathAbs(indRightValue - indLeftValue) <= i_indEqualEps;

   if(extType == EXTREMUM_TYPE_MIN)
   {
      if(indRightValue > indLeftValue && priceRightValue < priceLeftValue)
         return TITLE_CLASS_A;   // RD bullish: price lower low, indicator higher low
      if(indRightValue > indLeftValue && priceEqual)
         return TITLE_CLASS_B;   // ED bullish: price ~equal low, indicator higher low
      if(indEqual && priceRightValue < priceLeftValue)
         return TITLE_CLASS_C;   // RD bullish: price lower low, indicator flat

      return TITLE_CLASS_H;       // HD
   }

   if(indRightValue < indLeftValue && priceRightValue > priceLeftValue)
      return TITLE_CLASS_A;   // RD bearish: price higher high, indicator lower high
   if(indRightValue < indLeftValue && priceEqual)
      return TITLE_CLASS_B;   // ED bearish: price ~equal high, indicator lower high
   if(indEqual && priceRightValue > priceLeftValue)
      return TITLE_CLASS_C;   // RD bearish: price higher high, indicator flat

   return TITLE_CLASS_H;       // HD
}

//+------------------------------------------------------------------+
//| Divergence class, visibility and color                           |
//+------------------------------------------------------------------+
bool IsShowDivergence(double indRightValue, double indLeftValue,
                      double priceRightValue, double priceLeftValue,
                      ENUM_EXTREMUM_TYPE extType, string &divClass, color &clr)
{
   divClass = GetDivergenceType(indRightValue, indLeftValue, priceRightValue, priceLeftValue, extType);

   if((i_showRD == NO && divClass == TITLE_CLASS_A) ||   // RD (class A or C)
      (i_showED == NO && divClass == TITLE_CLASS_B) ||   // ED
      (i_showHD == NO && divClass == TITLE_CLASS_H))     // HD
      return false;

   if(divClass == TITLE_CLASS_A)
      clr = (extType == EXTREMUM_TYPE_MIN) ? i_bullsDivAColor : i_bearsDivAColor;
   if(divClass == TITLE_CLASS_B)
      clr = (extType == EXTREMUM_TYPE_MIN) ? i_bullsDivBColor : i_bearsDivBColor;
   if(divClass == TITLE_CLASS_H)
      clr = (extType == EXTREMUM_TYPE_MIN) ? i_bullsDivHColor : i_bearsDivHColor;

   return true;
}

//+------------------------------------------------------------------+
//| Alert and push notification                                      |
//+------------------------------------------------------------------+
void SignalOnDivergence(string text)
{
   static datetime lastSignal = 0;
   if(lastSignal >= p_time[0])
      return;

   lastSignal = p_time[0];

   if(i_isAlert == YES)
      Alert(_Symbol, ", ", g_tfName, ": ", text);

   if(i_isPush == YES)
      SendNotification(_Symbol + ", " + g_tfName + ": " + text);
}

//+------------------------------------------------------------------+
//| Checking the coincidence of price and indicator charts           |
//+------------------------------------------------------------------+
bool IsChartsCoincidence(int leftBarIndex, int rightBarIndex, ENUM_EXTREMUM_TYPE extremumType)
{
   double prevPriceValue = GetMarketPrice(leftBarIndex + 1, extremumType);
   double prevIndValue   = g_indValues[leftBarIndex + 1];
   rightBarIndex--;

   for(int i = leftBarIndex; i >= rightBarIndex; i--)
   {
      double curPriceValue = GetMarketPrice(i, extremumType);
      double curIndValue   = g_indValues[i];

      if((curPriceValue > prevPriceValue && curIndValue <= prevIndValue) ||
         (curPriceValue < prevPriceValue && curIndValue >= prevIndValue) ||
         (curPriceValue == prevPriceValue && curIndValue != prevIndValue))
         return false;

      prevPriceValue = curPriceValue;
      prevIndValue   = curIndValue;
   }

   return true;
}

//+------------------------------------------------------------------+
//| Find, classify and display the divergence                        |
//+------------------------------------------------------------------+
bool DefineAndShowDivergence(ENUM_EXTREMUM_TYPE extremumType,
                             int rightBarIndex, int leftBarIndex,
                             int priceRightBarIndex, int priceLeftBarIndex)
{
   double indRightValue   = g_indValues[rightBarIndex];
   double indLeftValue    = g_indValues[leftBarIndex];
   double priceRightValue = GetMarketPrice(priceRightBarIndex, extremumType);
   double priceLeftValue  = GetMarketPrice(priceLeftBarIndex, extremumType);

   // Is there a divergence at all?
   if((indRightValue > indLeftValue && priceRightValue > priceLeftValue) ||
      (indRightValue < indLeftValue && priceRightValue < priceLeftValue))
      return false;

   // Does one of the indicator values break the divergence line?
   if(IsDivLineBreak(extremumType, PRICE_TYPE_INDICATOR, leftBarIndex, rightBarIndex))
      return false;

   // Does one of the market prices break the divergence line?
   if(IsDivLineBreak(extremumType, PRICE_TYPE_MARKET, priceLeftBarIndex, priceRightBarIndex))
      return false;

   string divClass = "";
   color  clr = clrNONE;
   if(!IsShowDivergence(indRightValue, indLeftValue, priceRightValue, priceLeftValue,
                        extremumType, divClass, clr))
      return false;

   // Price and indicator chart coincidence filter
   if(i_useCoincidenceCharts == ON)
      if(!IsChartsCoincidence((int)MathMax(leftBarIndex, priceLeftBarIndex),
                              (int)MathMin(rightBarIndex, priceRightBarIndex), extremumType))
         return false;

   // Overlap of the current divergence line with the previous one
   if(i_excludeOverlaps == ON)
      if(p_time[(int)MathMax(leftBarIndex, priceLeftBarIndex)] <= g_lastDivergenceTime)
         return false;

   string divType = (extremumType == EXTREMUM_TYPE_MIN) ? "Bullish " : "Bearish ";

   if(rightBarIndex == 2 || priceRightBarIndex == 2)
      SignalOnDivergence(divType + divClass);

   ShowTrendLine(g_indSubWindow, p_time[rightBarIndex], indRightValue,
                 p_time[leftBarIndex], indLeftValue, divType + divClass, clr);

   ShowTrendLine(0, p_time[priceRightBarIndex], priceRightValue,
                 p_time[priceLeftBarIndex], priceLeftValue, divType + divClass, clr);

   return true;
}

//+------------------------------------------------------------------+
//| Indicator extremum inside the given interval                     |
//+------------------------------------------------------------------+
int GetIndicatorExtremumAtInterval(int barIndex, int total, ENUM_EXTREMUM_TYPE extType)
{
   int limit = (int)MathMin(barIndex + i_findExtInterval, total);
   for(int i = barIndex; i < limit; i++)
      if(GetBufferExtremum(i, total, g_indValues) == extType)
         return i;

   return -1;
}

//+------------------------------------------------------------------+
//| Market extremum inside the given interval                        |
//+------------------------------------------------------------------+
int GetMarketExtremumAtInterval(int barIndex, int total, ENUM_EXTREMUM_TYPE extType)
{
   int limit = (int)MathMin(barIndex + i_findExtInterval, total);
   for(int i = barIndex; i < limit; i++)
   {
      if(i_marketAppliedPrice == MARKET_APPLIED_PRICE_HIGHLOW)
      {
         if(extType == EXTREMUM_TYPE_MAX)
            if(GetBufferExtremum(i, total, p_high) == extType)
               return i;

         if(extType == EXTREMUM_TYPE_MIN)
            if(GetBufferExtremum(i, total, p_low) == extType)
               return i;
      }
      else
         if(GetBufferExtremum(i, total, p_close) == extType)
            return i;
   }

   return -1;
}

//+------------------------------------------------------------------+
//| Pair of corresponding extrema: indicator + market                |
//+------------------------------------------------------------------+
bool IsPairExtremums(int barIndex, int total, ENUM_EXTREMUM_TYPE neededExtType,
                     int &indExtBarIndex, int &priceExtBarIndex)
{
   indExtBarIndex   = barIndex;
   priceExtBarIndex = barIndex;

   ENUM_EXTREMUM_TYPE divExtType = GetBufferExtremum(barIndex, total, g_indValues);
   if(divExtType == EXTREMUM_TYPE_NONE ||
      (neededExtType != EXTREMUM_TYPE_NONE && divExtType != neededExtType))
   {
      divExtType = GetMarketExtremum(barIndex, total, neededExtType);
      if(divExtType == EXTREMUM_TYPE_NONE)
         return false;

      indExtBarIndex = GetIndicatorExtremumAtInterval(barIndex, total, divExtType);
      if(indExtBarIndex < 0)
         return false;
   }
   else
   {
      priceExtBarIndex = GetMarketExtremumAtInterval(barIndex, total, divExtType);
      if(priceExtBarIndex < 0)
         return false;
   }

   return true;
}

//+------------------------------------------------------------------+
//| Search the left extrema of price and indicator                   |
//+------------------------------------------------------------------+
bool SearchLeftReferencePoint(int total, int rightIndExtBarIndex, int rightPriceExtBarIndex,
                              ENUM_EXTREMUM_TYPE divExtType)
{
   bool result = false;
   int startBarIndex = (int)MathMax(rightIndExtBarIndex, rightPriceExtBarIndex) + 1;
   int lastBar       = (int)MathMin(startBarIndex + i_divergenceDepth, total);
   int leftPriceExtBarIndex = -1, leftIndExtBarIndex = -1;

   for(int i = startBarIndex; i < lastBar; i++)
   {
      if(!IsPairExtremums(i, total, divExtType, leftIndExtBarIndex, leftPriceExtBarIndex))
         continue;

      if(DefineAndShowDivergence(divExtType,
                                 rightIndExtBarIndex + 1, leftIndExtBarIndex + 1,
                                 rightPriceExtBarIndex + 1, leftPriceExtBarIndex + 1))
         result = true;
   }

   return result;
}

//+------------------------------------------------------------------+
//| Process bar: indicator extremum first, then market extremum      |
//+------------------------------------------------------------------+
bool ProcessByIndicatorExtremum(int barIndex, int total)
{
   ENUM_EXTREMUM_TYPE divExtType = GetBufferExtremum(barIndex, total, g_indValues);
   if(divExtType == EXTREMUM_TYPE_NONE)
      return false;

   int priceExtBarIndex = GetMarketExtremumAtInterval(barIndex, total, divExtType);
   if(priceExtBarIndex < 0)
      return false;

   return SearchLeftReferencePoint(total, barIndex, priceExtBarIndex, divExtType);
}

//+------------------------------------------------------------------+
//| Process bar: market extremum first, then indicator extremum      |
//+------------------------------------------------------------------+
bool ProcessByMarketExtremum(int barIndex, int total, ENUM_EXTREMUM_TYPE desiredExtremum)
{
   ENUM_EXTREMUM_TYPE divExtType = GetMarketExtremum(barIndex, total, desiredExtremum);
   if(divExtType == EXTREMUM_TYPE_NONE)
      return false;

   int indExtBarIndex = GetIndicatorExtremumAtInterval(barIndex, total, divExtType);
   if(indExtBarIndex < 0)
      return false;

   return SearchLeftReferencePoint(total, indExtBarIndex, barIndex, divExtType);
}

//+------------------------------------------------------------------+
//| Process the specified bar                                        |
//+------------------------------------------------------------------+
void ProcessBar(int barIndex, int total)
{
   bool result = false;

   if(ProcessByIndicatorExtremum(barIndex, total))
      result = true;

   if(i_marketAppliedPrice == MARKET_APPLIED_PRICE_CLOSE)
   {
      if(ProcessByMarketExtremum(barIndex, total, EXTREMUM_TYPE_NONE))
         result = true;
   }
   else
   {
      if(ProcessByMarketExtremum(barIndex, total, EXTREMUM_TYPE_MAX) ||
         ProcessByMarketExtremum(barIndex, total, EXTREMUM_TYPE_MIN))
         result = true;
   }

   if(result)
      g_lastDivergenceTime = p_time[barIndex + 1];
}

//+------------------------------------------------------------------+
//| Calculate the indicator values for the recalculated range        |
//| Returns false while the terminal has not prepared the data yet   |
//+------------------------------------------------------------------+
bool CalculateValues(int limit, int total)
{
   //--- William Blau: EMA(period2) - EMA(period1), then EMA(period3).
   // EMAs computed manually from price, seeded at the oldest bar (like MT4
   // iMA), because MT5 iMA handles return EMPTY_VALUE until `period` bars
   // exist - which breaks large periods on shorter charts.
   if(i_indicatorType == WILLIAM_BLAU)
   {
      if(total + 1 > g_loaded)
      {
         static bool reported = false;
         if(!reported)
         {
            Print("DivViewer: not enough market data for William Blau, total=", total, " loaded=", g_loaded);
            reported = true;
         }
         return false;
      }

      int p1 = (w_period1 < 1) ? 1 : w_period1;
      int p2 = (w_period2 < 1) ? 1 : w_period2;
      int p3 = (w_period3 < 1) ? 1 : w_period3;

      double k1 = 2.0 / (p1 + 1.0);
      double k2 = 2.0 / (p2 + 1.0);
      double k3 = 2.0 / (p3 + 1.0);

      double ema1 = GetPrice(total);
      double ema2 = GetPrice(total);
      g_tempBuffer[total] = ema2 - ema1;

      for(int i = total - 1; i >= 0; i--)
      {
         double px = GetPrice(i);
         ema1 = px * k1 + ema1 * (1.0 - k1);
         ema2 = px * k2 + ema2 * (1.0 - k2);
         g_tempBuffer[i] = ema2 - ema1;
      }

      double ema3 = g_tempBuffer[total];
      g_indValues[total] = ema3;

      for(int i = total - 1; i >= 0; i--)
      {
         ema3 = g_tempBuffer[i] * k3 + ema3 * (1.0 - k3);
         g_indValues[i] = ema3;
      }
      return true;
   }

   //--- Derivative: calculated manually
   if(i_indicatorType == DERIVATIVE)
   {
      for(int i = limit; i >= 0; i--)
         g_indValues[i] = 100.0 * (GetPrice(i) - GetPrice(i + w_period1)) / w_period1;
      return true;
   }

   //--- Any other indicator: one CopyBuffer for the whole recalculated range
   int handle = (i_indicatorType == CUSTOM) ? g_hCustom : g_hMain;
   int bufnum = (i_indicatorType == CUSTOM) ? i_customBuffer : 0;

   if(handle == INVALID_HANDLE)
   {
      static bool reported0 = false;
      if(!reported0)
      {
         Print("DivViewer: invalid handle, type=", EnumToString(i_indicatorType),
               " error=", GetLastError());
         reported0 = true;
      }
      return false;
   }

   int cnt = limit + 1;

   //--- CopyBuffer itself is the readiness check: it returns the number of
   // bars actually copied (<=0 while the handle is still calculating).
   int copied = CopyBuffer(handle, bufnum, 0, cnt, g_baseBuf);

   if(copied <= 0)
   {
      static bool reported = false;
      if(!reported)
      {
         Print("DivViewer: CopyBuffer not ready, type=", EnumToString(i_indicatorType),
               " handle=", handle, " copied=", copied, " cnt=", cnt,
               " error=", GetLastError(), " bars=", Bars(_Symbol, _Period));
         reported = true;
      }
      return false;
   }

   ArraySetAsSeries(g_baseBuf, true);

   for(int i = 0; i < copied; i++)
   {
      double v = g_baseBuf[i];
      if(v == EMPTY_VALUE || !MathIsValidNumber(v))
         v = EMPTY_VALUE;
      g_indValues[i] = v;
   }

   if(copied < cnt)
   {
      // partial data: show what we have, retry full recalculation next timer tick
      return false;
   }

   return true;
}

//+------------------------------------------------------------------+
//| Core calculation: load data, compute values, find divergences    |
//| Returns rates_total on success, 0 while data is not ready yet    |
//+------------------------------------------------------------------+
int CalculateAndDraw(int rates_total, int prev_calculated)
{
   if(!g_activate)
      return rates_total;

   if(rates_total < 5)
      return 0;

   //--- find our own subwindow (no-arg form is valid inside an indicator)
   if(g_indSubWindow < 0)
   {
      g_indSubWindow = ChartWindowFind();
      if(g_indSubWindow < 0)
         g_indSubWindow = ChartWindowFind(ChartID(), g_indName);
      if(g_indSubWindow < 0)
      {
         static bool reported = false;
         if(!reported)
         {
            Print("DivViewer: unable to find subwindow, name='", g_indName, "' chart=", ChartID());
            reported = true;
         }
         return 0;
      }
   }

   int total = 0;
   int limit = GetRecalcIndex(total, rates_total, prev_calculated);

   //--- the number of bars we need in the price arrays
   int extra = i_divergenceDepth + i_findExtInterval + 4 + ((w_period1 > 1) ? w_period1 : 1);
   int need  = (int)MathMin((double)rates_total, (double)total + extra + 1);
   if(!LoadMarketData(need))
   {
      g_lastRates = 0;   // force full recalculation on next attempt
      return 0;
   }

   if(!CalculateValues(limit, total))
   {
      g_lastRates = 0;   // force full recalculation on next attempt
      return 0;
   }

   {
      static bool reportedOk = false;
      if(!reportedOk)
      {
         Print("DivViewer: calculation OK, rates=", rates_total, " total=", total,
               " limit=", limit, " loaded=", g_loaded);
         reportedOk = true;
      }
   }

   //--- search and display divergences
   int skip = i_divergenceDepth + i_findExtInterval + 2;
   for(int i = limit; i > 0; i--)
   {
      if(i + skip >= total)
         continue;
      if(g_indValues[i] == EMPTY_VALUE)
         continue;

      ProcessBar(i, total);
   }

   g_lastRates = rates_total;
   ChartRedraw();
   return rates_total;
}

//+------------------------------------------------------------------+
//| Custom indicator iteration function                              |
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
   return CalculateAndDraw(rates_total, prev_calculated);
}

//+------------------------------------------------------------------+
//| Timer: keep recalculating even when the market is closed         |
//| (no ticks means OnCalculate is never called)                     |
//+------------------------------------------------------------------+
void OnTimer()
{
   if(!g_activate)
      return;

   int rates = Bars(_Symbol, _Period);
   if(rates <= 0)
      return;

   {
      static bool reported = false;
      if(!reported)
      {
         Print("DivViewer: OnTimer fired, rates=", rates);
         reported = true;
      }
   }

   CalculateAndDraw(rates, g_lastRates);
}
