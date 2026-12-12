import 'package:intl/intl.dart';

/// Shared currency, coin, date, and number formatting helpers.
class AppFormatters {
  AppFormatters._();

  static double khrPerUsd = 4100.0;

  static final NumberFormat _usd = NumberFormat.currency(
    locale: 'en_US',
    symbol: '\$',
    decimalDigits: 2,
  );

  static final NumberFormat _khr = NumberFormat('#,##0', 'en_US');
  static final NumberFormat _coins = NumberFormat('#,##0', 'en_US');

  static final DateFormat _date = DateFormat('MMM d, yyyy');
  static final DateFormat _dateTime = DateFormat('MMM d, yyyy • h:mm a');

  static String currency(num amount) => _usd.format(amount);

  static String currencyKhr(num usdAmount, {double? rate}) {
    final activeRate = rate ?? khrPerUsd;
    final khrVal = (usdAmount * activeRate).round();
    return '${_khr.format(khrVal)} ៛';
  }

  static String displayMoney(
    num usdAmount, {
    String currencyCode = 'USD',
    double? khrRate,
  }) {
    if (currencyCode.toUpperCase() == 'KHR') {
      return currencyKhr(usdAmount, rate: khrRate);
    }
    return currency(usdAmount);
  }

  static String coins(int count) => '${_coins.format(count)} Coins';

  static double coinsToUsd(int coins, {int coinsPerUsd = 100}) {
    if (coinsPerUsd <= 0) return 0;
    return coins / coinsPerUsd;
  }

  static String date(DateTime? dt) =>
      dt == null ? '-' : _date.format(dt.toLocal());

  static String dateTime(DateTime? dt) =>
      dt == null ? '-' : _dateTime.format(dt.toLocal());

  static String slugify(String input) {
    final lower = input.trim().toLowerCase();
    final cleaned = lower.replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    return cleaned.replaceAll(RegExp(r'^-+|-+$'), '');
  }
}
