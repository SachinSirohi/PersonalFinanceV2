import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

import '../models/ai_provider_config.dart';

/// Persists AI provider config (secure) and onboarding state.
/// Does not persist email/app password; user logs in each session.
class AppStateService {
  static const _keyAIProviderConfig = 'ai_provider_config';
  static const _keyAIProviderType = 'ai_provider_type';
  static const _keyAIVerified = 'ai_verified';
  
  // Legacy Gemini keys (for migration)
  static const _keyGeminiApiKey = 'gemini_api_key';
  static const _keyGeminiModel = 'gemini_model';
  static const _keyGeminiKeyVerified = 'gemini_key_verified';
  
  static const _keyUserCountry = 'user_country';
  static const _keyOnboardingStep = 'onboarding_step';

  static const String defaultModel = 'gemini-2.0-flash-exp';
  static const int onboardingTotalSteps = 12;

  final FlutterSecureStorage _secure = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  Future<String?> getGeminiApiKey() async {
    return _secure.read(key: _keyGeminiApiKey);
  }

  Future<void> setGeminiApiKey(String value) async {
    if (value.isEmpty) {
      await _secure.delete(key: _keyGeminiApiKey);
    } else {
      await _secure.write(key: _keyGeminiApiKey, value: value);
    }
  }

  Future<bool> isGeminiKeyVerified() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyGeminiKeyVerified) ?? false;
  }

  Future<void> setGeminiKeyVerified(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyGeminiKeyVerified, value);
  }

  Future<String> getGeminiModel() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyGeminiModel) ?? defaultModel;
  }

  Future<void> setGeminiModel(String model) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyGeminiModel, model);
  }

  /// Save AI provider configuration (includes API key, securely stored)
  Future<void> saveAIProviderConfig(AIProviderConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    
    // Store provider type
    await prefs.setString(_keyAIProviderType, config.provider.id);
    
    // Store verified status
    await prefs.setBool(_keyAIVerified, config.verified);
    
    // Store config (with API key stored securely)
    final configJson = config.toJson();
    final apiKey = configJson['apiKey'] as String?;
    
    // Store API key securely if present
    if (apiKey != null && apiKey.isNotEmpty) {
      await _secure.write(key: _keyAIProviderConfig, value: apiKey);
      configJson['apiKey'] = null; // Remove from JSON before storing
    } else {
      await _secure.delete(key: _keyAIProviderConfig);
    }
    
    // Store rest of config in SharedPreferences
    await prefs.setString('${_keyAIProviderConfig}_data', jsonEncode(configJson));
  }

  /// Get AI provider configuration
  Future<AIProviderConfig?> getAIProviderConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final configDataJson = prefs.getString('${_keyAIProviderConfig}_data');
    
    if (configDataJson != null) {
      final configJson = jsonDecode(configDataJson) as Map<String, dynamic>;
      
      // Retrieve API key from secure storage
      final apiKey = await _secure.read(key: _keyAIProviderConfig);
      configJson['apiKey'] = apiKey;
      
      return AIProviderConfig.fromJson(configJson);
    }
    
    // Migration: Check if old Gemini config exists
    final oldApiKey = await _secure.read(key: _keyGeminiApiKey);
    if (oldApiKey != null && oldApiKey.isNotEmpty) {
      final oldModel = prefs.getString(_keyGeminiModel) ?? defaultModel;
      final oldVerified = prefs.getBool(_keyGeminiKeyVerified) ?? false;
      
      // Create new config from old data
      final migratedConfig = AIProviderConfig(
        provider: AIProvider.gemini,
        apiKey: oldApiKey,
        model: oldModel,
        verified: oldVerified,
      );
      
      // Save in new format
      await saveAIProviderConfig(migratedConfig);
      
      return migratedConfig;
    }
    
    return null;
  }

  /// Check if AI provider is configured and verified
  Future<bool> isAIVerified() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyAIVerified) ?? false;
  }

  /// Clear AI provider configuration
  Future<void> clearAIConfig() async {
    await _secure.delete(key: _keyAIProviderConfig);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyAIProviderType);
    await prefs.remove(_keyAIVerified);
    await prefs.remove('${_keyAIProviderConfig}_data');
    
    // Also clear old Gemini keys
    await clearGeminiState();
  }

  // Legacy Gemini methods (kept for backward compatibility)
  /// True if user should see onboarding (no AI provider configured)
  Future<bool> shouldShowOnboarding() async {
    return !(await isAIVerified());
  }

  /// Clear Gemini key and verified state (e.g. for "Reset" in settings).
  Future<void> clearGeminiState() async {
    await _secure.delete(key: _keyGeminiApiKey);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyGeminiKeyVerified);
    await prefs.remove(_keyGeminiModel);
  }

  Future<String?> getUserCountry() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyUserCountry);
  }

  Future<void> setUserCountry(String country) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyUserCountry, country);
  }

  Future<int> getOnboardingStep() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyOnboardingStep) ?? 0;
  }

  Future<void> setOnboardingStep(int step) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyOnboardingStep, step);
  }
}
