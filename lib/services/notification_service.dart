import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Service for managing local notifications (budget alerts, reminders).
class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  static const String _keyBudgetAlerts = 'notifications_budget_alerts';
  static const String _keyWeeklySummary = 'notifications_weekly_summary';
  static const String _keyBudgetAlertSentPrefix = 'budget_alert_sent';

  Future<void> initialize() async {
    if (_initialized) return;
    
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    
    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );
    
    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onNotificationTapped,
    );
    
    _initialized = true;
  }

  void _onNotificationTapped(NotificationResponse response) {
    // Handle notification tap - can navigate to specific screen
    // For now, just log the payload
    final payload = response.payload;
    if (payload != null) {
      // Could emit an event or navigate based on payload
    }
  }

  /// Request notification permissions (iOS/Android 13+)
  Future<bool> requestPermissions() async {
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    
    bool granted = false;
    if (android != null) {
      granted = await android.requestNotificationsPermission() ?? false;
    }
    if (ios != null) {
      granted = await ios.requestPermissions(alert: true, badge: true, sound: true) ?? false;
    }
    return granted;
  }

  /// Show a budget alert notification
  Future<void> showBudgetAlert({
    required String category,
    required double percentage,
    required String currency,
    required double spent,
    required double budget,
  }) async {
    if (!await _areBudgetAlertsEnabled()) return;
    
    final title = percentage >= 100 
        ? '⚠️ Budget exceeded: $category'
        : '⏰ Budget warning: $category';
    final body = percentage >= 100
        ? 'You\'ve spent $currency ${spent.toStringAsFixed(0)} of $currency ${budget.toStringAsFixed(0)} budget (${percentage.toStringAsFixed(0)}%)'
        : 'You\'ve used ${percentage.toStringAsFixed(0)}% of your $category budget';
    
    await _showNotification(
      id: category.hashCode,
      title: title,
      body: body,
      payload: 'budget:$category',
    );
  }

  /// Shows a budget alert only once per category/period/threshold (80 or 100).
  Future<void> showBudgetAlertOnce({
    required String category,
    required String periodKey,
    required int threshold,
    required double percentage,
    required String currency,
    required double spent,
    required double budget,
  }) async {
    if (!await _areBudgetAlertsEnabled()) return;
    final prefs = await SharedPreferences.getInstance();
    final key = '$_keyBudgetAlertSentPrefix|$periodKey|$category|$threshold';
    final alreadySent = prefs.getBool(key) ?? false;
    if (alreadySent) return;
    await showBudgetAlert(
      category: category,
      percentage: percentage,
      currency: currency,
      spent: spent,
      budget: budget,
    );
    await prefs.setBool(key, true);
  }

  /// Show weekly spending summary
  Future<void> showWeeklySummary({
    required String currency,
    required double totalSpent,
    required double totalIncome,
    required String topCategory,
  }) async {
    if (!await _isWeeklySummaryEnabled()) return;
    
    final savings = totalIncome - totalSpent;
    final savingsRate = totalIncome > 0 ? (savings / totalIncome * 100) : 0;
    
    await _showNotification(
      id: 1001,
      title: '📊 Weekly Summary',
      body: 'Spent: $currency ${totalSpent.toStringAsFixed(0)} | Saved: ${savingsRate.toStringAsFixed(0)}% | Top: $topCategory',
      payload: 'weekly_summary',
    );
  }

  /// Show goal progress notification
  Future<void> showGoalProgress({
    required String goalName,
    required double progress,
    required bool achieved,
  }) async {
    final title = achieved 
        ? '🎉 Goal achieved: $goalName!'
        : '📈 Goal progress: $goalName';
    final body = achieved
        ? 'Congratulations! You\'ve reached your financial goal!'
        : 'You\'re ${(progress * 100).toStringAsFixed(0)}% of the way there!';
    
    await _showNotification(
      id: goalName.hashCode,
      title: title,
      body: body,
      payload: 'goal:$goalName',
    );
  }

  /// Show bill reminder
  Future<void> showBillReminder({
    required String billName,
    required String currency,
    required double amount,
    required int daysUntilDue,
  }) async {
    final title = daysUntilDue == 0
        ? '💳 Bill due today: $billName'
        : '📅 Upcoming bill: $billName';
    final body = daysUntilDue == 0
        ? '$currency ${amount.toStringAsFixed(0)} is due today'
        : '$currency ${amount.toStringAsFixed(0)} due in $daysUntilDue days';
    
    await _showNotification(
      id: billName.hashCode + daysUntilDue,
      title: title,
      body: body,
      payload: 'bill:$billName',
    );
  }

  Future<void> _showNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      'finpulse_notifications',
      'FinPulse Notifications',
      channelDescription: 'Budget alerts and financial insights',
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    );
    
    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );
    
    const details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );
    
    await _plugin.show(id, title, body, details, payload: payload);
  }

  // Settings management

  Future<bool> _areBudgetAlertsEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyBudgetAlerts) ?? true;
  }

  Future<void> setBudgetAlertsEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyBudgetAlerts, enabled);
  }

  Future<bool> areBudgetAlertsEnabled() => _areBudgetAlertsEnabled();

  Future<bool> _isWeeklySummaryEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyWeeklySummary) ?? true;
  }

  Future<void> setWeeklySummaryEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyWeeklySummary, enabled);
  }

  Future<bool> isWeeklySummaryEnabled() => _isWeeklySummaryEnabled();

  /// Cancel all notifications
  Future<void> cancelAll() async {
    await _plugin.cancelAll();
  }

  /// Cancel a specific notification by ID
  Future<void> cancel(int id) async {
    await _plugin.cancel(id);
  }
}
