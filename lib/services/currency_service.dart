import 'dart:convert';
import 'dart:developer' as developer;
import 'package:flutter/foundation.dart';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/debug_probe.dart';

/// Log helper that works in both debug and release mode.
void _log(String message) {
  developer.log(message, name: 'CurrencyService');
}

/// Preferred currency for analysis; all amounts are converted to this for display/summary.
/// Exchange rates from Frankfurter (free, no key): https://api.frankfurter.app/
/// Singleton so rates loaded once are shared across the app.
class CurrencyService {
  static final CurrencyService _instance = CurrencyService._internal();
  factory CurrencyService() => _instance;
  CurrencyService._internal();

  static const String _keyPreferred = 'preferred_currency';
  static const String _keyRatesCache = 'exchange_rates_cache';
  static const String _keyRatesDate = 'exchange_rates_date';

  static const String defaultPreferred = 'INR';
  
  /// Currencies supported by the app (shown in picker).
  static const List<String> supportedCurrencies = [
    'INR', // Indian Rupee
    'AED', // UAE Dirham (not in Frankfurter API, use fallback rate)
    'EUR', // Euro
    'USD', // US Dollar
    'GBP', // British Pound
    'CAD', // Canadian Dollar
    'AUD', // Australian Dollar
    'SGD', // Singapore Dollar
    'JPY', // Japanese Yen
    'CNY', // Chinese Yuan
    'CHF', // Swiss Franc
    'SEK', // Swedish Krona
    'NZD', // New Zealand Dollar
    'HKD', // Hong Kong Dollar
    'KRW', // South Korean Won
    'MXN', // Mexican Peso
    'BRL', // Brazilian Real
    'ZAR', // South African Rand
    'TRY', // Turkish Lira
  ];
  
  /// Currencies actually available in Frankfurter API.
  static const List<String> _frankfurterCurrencies = [
    'AUD', 'BRL', 'CAD', 'CHF', 'CNY', 'EUR', 'GBP', 'HKD',
    'INR', 'JPY', 'KRW', 'MXN', 'NZD', 'SEK', 'SGD', 'TRY', 'ZAR',
  ];
  
  /// Fallback rates for ALL currencies (relative to USD).
  /// Updated: 2026-02-14
  static const Map<String, double> _fallbackRates = {
    'USD': 1.0,      // US Dollar (base)
    'AED': 3.6725,   // UAE Dirham (pegged)
    'AUD': 1.54,     // Australian Dollar
    'BRL': 5.70,     // Brazilian Real
    'CAD': 1.36,     // Canadian Dollar
    'CHF': 0.88,     // Swiss Franc
    'CNY': 7.24,     // Chinese Yuan
    'EUR': 0.93,     // Euro
    'GBP': 0.79,     // British Pound
    'HKD': 7.82,     // Hong Kong Dollar (pegged)
    'INR': 83.50,    // Indian Rupee
    'JPY': 149.50,   // Japanese Yen
    'KRW': 1340.0,   // South Korean Won
    'MXN': 17.10,    // Mexican Peso
    'NZD': 1.68,     // New Zealand Dollar
    'SEK': 10.50,    // Swedish Krona
    'SGD': 1.34,     // Singapore Dollar
    'TRY': 32.50,    // Turkish Lira
    'ZAR': 18.50,    // South African Rand
    'RUB': 90.0,     // Russian Ruble
  };

  /// Rates from USD to each currency (e.g. rates['INR'] = 83.12).
  Map<String, double> _rates = {};
  bool _ratesLoaded = false;

  Future<String> getPreferredCurrency() async {
    final prefs = await SharedPreferences.getInstance();
    final s = prefs.getString(_keyPreferred);
    if (s != null && supportedCurrencies.contains(s)) return s;
    return defaultPreferred;
  }

  Future<void> setPreferredCurrency(String code) async {
    if (!supportedCurrencies.contains(code)) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyPreferred, code);
  }

  /// Last date rates were successfully fetched (for display).
  String? _ratesAsOfDate;

  /// Date of last successful fetch (e.g. "Feb 10, 2026").
  String? get ratesAsOfDate => _ratesAsOfDate;

  /// Force refresh rates from API (ignores cache). Call when user taps "Refresh rates".
  Future<bool> forceRefreshRates() async {
    _ratesLoaded = false;
    _rates = {};
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyRatesCache);
    await prefs.remove(_keyRatesDate);
    await ensureRatesLoaded();
    return _ratesAsOfDate != null;
  }

  /// Ensure rates are loaded (from cache or API).
  Future<void> ensureRatesLoaded() async {
    if (_ratesLoaded && _rates.isNotEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(_keyRatesCache);
    final cachedDate = prefs.getString(_keyRatesDate);
    final today = DateTime.now().toIso8601String().substring(0, 10);
    if (cached != null && cachedDate == today) {
      try {
        final map = jsonDecode(cached) as Map<String, dynamic>;
        _rates = map.map((k, v) => MapEntry(k, (v as num).toDouble()));
        _rates['USD'] = 1.0;
        // Add fallback rates if missing
        _addFallbackRates();
        _ratesLoaded = true;
        _ratesAsOfDate = today;
        _log('Loaded ${_rates.length} rates from cache');
        return;
      } catch (_) {}
    }
    try {
      // Only request currencies supported by Frankfurter API
      final symbols = _frankfurterCurrencies.join(',');
      final url = Uri.parse('https://api.frankfurter.app/latest?from=USD&to=$symbols');
      _log('Fetching rates from $url');
      final res = await http.get(url).timeout(const Duration(seconds: 15));
      _log('API response status=${res.statusCode}');
      // #region agent log
      debugProbe(
        runId: 'run-1',
        hypothesisId: 'H4',
        location: 'currency_service.dart:150',
        message: 'currency api response',
        data: {'statusCode': res.statusCode},
      );
      // #endregion
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final rates = data['rates'] as Map<String, dynamic>?;
        if (rates != null && rates.isNotEmpty) {
          _rates = {'USD': 1.0};
          for (final e in rates.entries) {
            _rates[e.key] = (e.value as num).toDouble();
          }
          // Add fallback rates for currencies not in Frankfurter API
          _addFallbackRates();
          _ratesLoaded = true;
          _ratesAsOfDate = today;
          _log('Loaded ${_rates.length} rates. AED=${_rates['AED']}, INR=${_rates['INR']}');
          // #region agent log
          debugProbe(
            runId: 'run-1',
            hypothesisId: 'H4',
            location: 'currency_service.dart:170',
            message: 'currency loaded from api',
            data: {
              'rateCount': _rates.length,
              'hasAED': _rates.containsKey('AED'),
              'hasINR': _rates.containsKey('INR'),
            },
          );
          // #endregion
          await prefs.setString(_keyRatesCache, jsonEncode(_rates));
          await prefs.setString(_keyRatesDate, today);
          return;
        }
      }
    } catch (e) {
      _log('API call failed: $e');
    }
    // If API fails, use fallback rates only
    if (_rates.isEmpty) {
      _rates = {'USD': 1.0};
      _addFallbackRates();
      if (_rates.length > 1) {
        _ratesLoaded = true;
        _ratesAsOfDate = 'fallback';
        _log('Using fallback rates only (${_rates.length} currencies)');
        // #region agent log
        debugProbe(
          runId: 'run-1',
          hypothesisId: 'H4',
          location: 'currency_service.dart:202',
          message: 'currency fallback in use',
          data: {'rateCount': _rates.length},
        );
        // #endregion
      }
    }
  }
  
  /// Add fallback rates for currencies not available in the API.
  void _addFallbackRates() {
    for (final entry in _fallbackRates.entries) {
      if (!_rates.containsKey(entry.key)) {
        _rates[entry.key] = entry.value;
      }
    }
  }

  /// Convert amount from source currency to target. Returns amount unchanged if same currency or rates unavailable.
  Future<double> convert(double amount, String fromCurrency, String toCurrency) async {
    if (fromCurrency.isEmpty) fromCurrency = 'INR';
    if (toCurrency.isEmpty) toCurrency = await getPreferredCurrency();
    if (fromCurrency == toCurrency) return amount;
    await ensureRatesLoaded();
    final fromRate = _rates[fromCurrency.toUpperCase()];
    final toRate = _rates[toCurrency.toUpperCase()];
    
    if (fromRate == null || fromRate == 0 || toRate == null) {
      debugPrint('❌ Currency conversion FAILED: $fromCurrency→$toCurrency (missing rate). Amount $amount returned UNCONVERTED.');
      return amount;
    }
    
    final result = amount * (toRate / fromRate);
    debugPrint('✓ Currency: $amount $fromCurrency → $result $toCurrency (rate: ${toRate/fromRate})');
    return result;
  }

  /// Convert amount to user's preferred currency.
  Future<double> toPreferred(double amount, String fromCurrency) async {
    final to = await getPreferredCurrency();
    return convert(amount, fromCurrency, to);
  }

  /// Synchronous convert using already-loaded rates. Call after ensureRatesLoaded().
  /// Returns [amount] unchanged if same currency or rate missing.
  double convertSync(double amount, String fromCurrency, String toCurrency) {
    if (fromCurrency.trim().isEmpty) fromCurrency = defaultPreferred;
    fromCurrency = fromCurrency.toUpperCase();
    if (toCurrency.trim().isEmpty) return amount;
    toCurrency = toCurrency.toUpperCase();
    if (fromCurrency == toCurrency) return amount;
    final fromRate = _rates[fromCurrency];
    final toRate = _rates[toCurrency];
    
    if (fromRate == null || fromRate == 0 || toRate == null) {
      debugPrint('❌ convertSync FAILED: $fromCurrency→$toCurrency (missing rate)');
      return amount;
    }
    
    return amount * (toRate / fromRate);
  }
  
  /// Check if rates are loaded (for debugging).
  bool get hasRates => _rates.isNotEmpty;
  
  /// Get number of loaded rates (for debugging).
  int get rateCount => _rates.length;

  /// Preferred currency code (must call ensureRatesLoaded + getPreferredCurrency first to have valid state).
  String? get cachedPreferred => null;
}
