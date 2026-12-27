import '../utils/money.dart';

/// Quick micro-loan & micro-expense presets engineered to solve the
/// "40/50 Tk hostel loan forgotten 10 times = 500 Tk" problem.
class QuickPresets {
  const QuickPresets._();

  /// Default 1-tap amount chips in Paisa for Quick-Log: ৳20, ৳30, ৳40, ৳50, ৳100, ৳200.
  static final List<int> microAmountsPaisa = [
    Money.fromTaka(20),
    Money.fromTaka(30),
    Money.fromTaka(40),
    Money.fromTaka(50),
    Money.fromTaka(100),
    Money.fromTaka(200),
  ];

  /// 4 compact 2-tap Instant Lend presets in Paisa: ৳20, ৳40, ৳50, ৳100.
  static final List<int> instantLendPresetsPaisa = [
    Money.fromTaka(20),
    Money.fromTaka(40),
    Money.fromTaka(50),
    Money.fromTaka(100),
  ];

  /// Standard bKash agent Cash-Out rate (1.85% = ৳18.50 per ৳1,000) used only
  /// as an editable helper suggestion when transferring bKash -> Hand Cash.
  static const double suggestedBkashCashOutRate = 0.0185;

  /// Standard Nagad agent Cash-Out rate (~1.25% app rate helper suggestion).
  static const double suggestedNagadCashOutRate = 0.0125;

  /// Default nightly anti-forgetting reminder time (10:00 PM).
  static const int defaultReminderHour = 22;
  static const int defaultReminderMinute = 0;
}
