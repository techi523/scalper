//+------------------------------------------------------------------+
//|                                                  TestSupport.mqh |
//|  Minimal deterministic assertion helpers for MQL5 test scripts.   |
//+------------------------------------------------------------------+
#ifndef VOL75_TEST_SUPPORT_MQH
#define VOL75_TEST_SUPPORT_MQH

int g_testPass = 0;
int g_testFail = 0;

void CheckTrue(const bool condition, const string name)
  {
   if(condition) { g_testPass++; PrintFormat("PASS %s", name); }
   else { g_testFail++; PrintFormat("FAIL %s", name); }
  }

void CheckFalse(const bool condition, const string name)
  {
   CheckTrue(!condition, name);
  }

void CheckClose(const double actual, const double expected, const double tolerance, const string name)
  {
   CheckTrue(MathAbs(actual - expected) <= tolerance,
             StringFormat("%s actual=%.10f expected=%.10f tol=%.10f", name, actual, expected, tolerance));
  }

void CheckPositive(const double value, const string name)
  {
   CheckTrue(IsFinitePositive(value), StringFormat("%s value=%.10f", name, value));
  }

void TestSummary(const string suite)
  {
   PrintFormat("SUMMARY suite=%s passed=%d failed=%d", suite, g_testPass, g_testFail);
   if(g_testFail == 0) PrintFormat("TEST_RESULT %s PASS", suite);
   else PrintFormat("TEST_RESULT %s FAIL", suite);
  }

#endif // VOL75_TEST_SUPPORT_MQH
