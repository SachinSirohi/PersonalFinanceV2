import 'dart:async';
import 'dart:developer' as developer;

import 'package:shared_preferences/shared_preferences.dart';

/// Rate limiter with exponential backoff for Gemini API calls.
/// Handles 429 errors and tracks daily quota (1500 requests/day for free tier).
class RateLimiter {
  static const int maxRetries = 3;
  static const Duration baseDelay = Duration(seconds: 4); // 15 RPM = 4 sec/request
  static const int dailyQuotaLimit = 1500; // Gemini free tier
  static const String _keyUsageDate = 'gemini_usage_date';
  static const String _keyUsageCount = 'gemini_usage_count';

  static Future<T> executeWithRetry<T>(
    Future<T> Function() operation, {
    void Function(int attempt, Duration delay)? onRetry,
  }) async {
    // Check daily quota before attempting
    await _checkDailyQuota();

    int attempt = 0;
    while (attempt < maxRetries) {
      try {
        final result = await operation();
        // Increment usage count on success
        await _incrementUsage();
        developer.log('API call succeeded, usage incremented', name: 'RateLimiter');
        return result;
      } catch (e) {
        final errorMsg = e.toString().toLowerCase();
        final isRateLimit = errorMsg.contains('429') ||
            errorMsg.contains('quota') ||
            errorMsg.contains('rate limit') ||
            errorMsg.contains('resource exhausted');

        if (isRateLimit) {
          attempt++;
          developer.log('Rate limit error detected, attempt $attempt/$maxRetries: $e', name: 'RateLimiter');
          if (attempt >= maxRetries) {
            throw RateLimitException(
              'Max retries ($maxRetries) exceeded for rate limit error: $e',
            );
          }

          // Exponential backoff: 4s, 8s, 16s
          final delay = baseDelay * (1 << attempt);
          developer.log('Backing off for ${delay.inSeconds}s before retry', name: 'RateLimiter');
          onRetry?.call(attempt, delay);
          await Future.delayed(delay);
        } else {
          // Non-rate-limit error, rethrow immediately
          developer.log('Non-rate-limit error, rethrowing: $e', name: 'RateLimiter');
          rethrow;
        }
      }
    }

    throw RateLimitException('Unexpected: max retries reached without return');
  }

  static Future<void> _checkDailyQuota() async {
    final prefs = await SharedPreferences.getInstance();
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final lastDate = prefs.getString(_keyUsageDate);

    if (lastDate != today) {
      // New day, reset counter
      developer.log('New day detected, resetting quota counter from $lastDate to $today', name: 'RateLimiter');
      await prefs.setString(_keyUsageDate, today);
      await prefs.setInt(_keyUsageCount, 0);
    } else {
      // Same day, check quota
      final count = prefs.getInt(_keyUsageCount) ?? 0;
      developer.log('Daily quota check: $count/$dailyQuotaLimit used', name: 'RateLimiter');
      if (count >= dailyQuotaLimit) {
        throw QuotaExceededException(
          'Daily Gemini quota exceeded ($dailyQuotaLimit requests). Try again tomorrow.',
        );
      }
    }
  }

  /// Increment usage counter after successful API call
  static Future<void> _incrementUsage() async {
    final prefs = await SharedPreferences.getInstance();
    final count = prefs.getInt(_keyUsageCount) ?? 0;
    await prefs.setInt(_keyUsageCount, count + 1);
  }

  /// Get current usage stats for display
  static Future<({int used, int limit, String date})> getUsageStats() async {
    final prefs = await SharedPreferences.getInstance();
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final lastDate = prefs.getString(_keyUsageDate);

    if (lastDate != today) {
      return (used: 0, limit: dailyQuotaLimit, date: today);
    }

    final count = prefs.getInt(_keyUsageCount) ?? 0;
    return (used: count, limit: dailyQuotaLimit, date: today);
  }

  /// Reset usage counter (for testing or manual reset)
  static Future<void> resetUsage() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyUsageDate);
    await prefs.remove(_keyUsageCount);
  }
}

/// Exception thrown when rate limit retries are exhausted
class RateLimitException implements Exception {
  final String message;
  RateLimitException(this.message);

  @override
  String toString() => 'RateLimitException: $message';
}

/// Exception thrown when daily quota is exceeded
class QuotaExceededException implements Exception {
  final String message;
  QuotaExceededException(this.message);

  @override
  String toString() => 'QuotaExceededException: $message';
}
