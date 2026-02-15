import 'dart:convert';

import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:http/http.dart' as http;

import 'dart:developer' as developer;

import 'app_state_service.dart';
import 'debug_logger.dart';

/// Verifies API key, generates content, and resolves model (with fallback).
class GeminiService {
  final AppStateService _appState = AppStateService();

  /// Verify that [apiKey] works with a minimal generateContent call.
  /// Uses [model] if provided, otherwise default.
  /// On quota/429 errors, retries once after 60s so temporary rate limits don't block onboarding.
  /// [onStatus] is called with a short message when retrying (e.g. for UI).
  Future<GeminiVerifyResult> verifyApiKey(
    String apiKey, {
    String? model,
    void Function(String message)? onStatus,
  }) async {
    await DebugLogger.instance.logGemini('Starting API key verification', data: {
      'model': model ?? AppStateService.defaultModel,
      'key_length': apiKey.trim().length,
      'key_prefix': apiKey.trim().substring(0, apiKey.trim().length > 10 ? 10 : apiKey.trim().length),
    });
    
    if (apiKey.trim().isEmpty) {
      await DebugLogger.instance.logGemini('Verification failed: Empty API key');
      return GeminiVerifyResult(success: false, error: 'Please enter an API key');
    }
    final modelName = model ?? AppStateService.defaultModel;
    developer.log('Verifying API key with model $modelName', name: 'GeminiService');

    Future<GeminiVerifyResult> doVerify() async {
      await DebugLogger.instance.logGemini('Calling GenerativeModel.generateContent for verification');
      final startTime = DateTime.now();
      
      try {
        final gen = GenerativeModel(apiKey: apiKey.trim(), model: modelName);
        final response = await gen.generateContent([Content.text('Say OK')])
            .timeout(const Duration(seconds: 15));
        
        final duration = DateTime.now().difference(startTime);
        final text = response.text?.trim();
        
        await DebugLogger.instance.logGemini('Verification API call completed', data: {
          'duration_ms': duration.inMilliseconds,
          'response_length': text?.length ?? 0,
          'response_preview': text != null && text.length > 50 ? '${text.substring(0, 50)}...' : text,
        });
        
        if (text != null && text.isNotEmpty) {
          developer.log('API key verification successful', name: 'GeminiService');
          await DebugLogger.instance.logGemini('API key verified successfully', data: {
            'model_used': modelName,
          });
          return GeminiVerifyResult(success: true, modelUsed: modelName);
        }
        
        await DebugLogger.instance.logGemini('Verification failed: Empty response from API');
        developer.log('API key verification failed: Empty response', name: 'GeminiService');
        return GeminiVerifyResult(success: false, error: 'Empty response from API');
      } catch (e) {
        final duration = DateTime.now().difference(startTime);
        await DebugLogger.instance.logError('Verification API call threw exception', data: {
          'duration_ms': duration.inMilliseconds,
          'exception': e.toString(),
          'exception_type': e.runtimeType.toString(),
        });
        rethrow;
      }
    }

    bool isQuotaOrRateLimit(String msg) {
      final lower = msg.toLowerCase();
      return lower.contains('429') ||
          lower.contains('quota') ||
          lower.contains('rate limit') ||
          lower.contains('resource exhausted') ||
          lower.contains('exceeded');
    }

    try {
      return await doVerify();
    } catch (e) {
      final msg = e.toString();
      final isQuota = isQuotaOrRateLimit(msg);
      final isModelError = msg.contains('404') ||
          msg.contains('not found') ||
          msg.contains('Invalid model') ||
          msg.contains('model');

      await DebugLogger.instance.logError('Verification failed', data: {
        'error_message': msg,
        'is_quota_error': isQuota,
        'is_model_error': isModelError,
      });

      if (isQuota) {
        developer.log('Quota/rate limit during verification, retrying once after 60s: $e', name: 'GeminiService');
        await DebugLogger.instance.logGemini('Quota/rate limit detected, will retry in 60s');
        
        onStatus?.call('Rate limit or quota hit. Retrying in 1 minute…');
        await Future<void>.delayed(const Duration(seconds: 60));
        
        await DebugLogger.instance.logGemini('Starting retry after 60s wait');
        try {
          final retryResult = await doVerify();
          if (retryResult.success) {
            await DebugLogger.instance.logGemini('Retry succeeded');
            return retryResult;
          }
        } catch (e2) {
          developer.log('Verification retry failed: $e2', name: 'GeminiService');
          await DebugLogger.instance.logError('Verification retry failed', data: {
            'error_message': e2.toString(),
          });
          return GeminiVerifyResult(
            success: false,
            error: 'Quota or rate limit. Wait a few minutes and try again. '
                'If your Google Cloud quota shows available, try again later.',
            isModelError: false,
          );
        }
        await DebugLogger.instance.logGemini('Retry completed but returned failure');
        return GeminiVerifyResult(
          success: false,
          error: 'Quota or rate limit. Wait a few minutes and try again.',
          isModelError: false,
        );
      }

      developer.log('API key verification error: $e', name: 'GeminiService');
      return GeminiVerifyResult(
        success: false,
        error: msg.length > 120 ? '${msg.substring(0, 120)}...' : msg,
        isModelError: isModelError,
      );
    }
  }

  /// Get API key and model from storage (for Analysis flow).
  Future<({String? apiKey, String model})> getStoredConfig() async {
    final apiKey = await _appState.getGeminiApiKey();
    final model = await _appState.getGeminiModel();
    return (apiKey: apiKey, model: model);
  }

  /// Call Gemini generateContent. On model error, tries to refresh model and retry once.
  Future<GenerateContentResponse> generateContent({
    required String apiKey,
    required String prompt,
    String? modelOverride,
  }) async {
    String model = modelOverride ?? await _appState.getGeminiModel();
    
    await DebugLogger.instance.logGemini('Calling generateContent', data: {
      'model': model,
      'prompt_length': prompt.length,
      'prompt_preview': prompt.length > 200 ? '${prompt.substring(0, 200)}...' : prompt,
    });
    
    final startTime = DateTime.now();
    
    try {
      final gen = GenerativeModel(apiKey: apiKey, model: model);
      final response = await gen.generateContent([Content.text(prompt)]);
      
      final duration = DateTime.now().difference(startTime);
      final responseText = response.text ?? '';
      
      await DebugLogger.instance.logGemini('generateContent completed', data: {
        'duration_ms': duration.inMilliseconds,
        'response_length': responseText.length,
        'has_response': responseText.isNotEmpty,
        'raw_response': responseText.length > 5000 
            ? '${responseText.substring(0, 5000)}... (truncated, full length: ${responseText.length})' 
            : responseText,
      });
      
      return response;
    } catch (e) {
      final duration = DateTime.now().difference(startTime);
      await DebugLogger.instance.logError('generateContent failed', data: {
        'duration_ms': duration.inMilliseconds,
        'error': e.toString(),
        'model': model,
      });
      
      final msg = e.toString();
      final isModelError = msg.contains('404') ||
          msg.contains('not found') ||
          msg.contains('Invalid model');
      if (isModelError) {
        await DebugLogger.instance.logGemini('Model error detected, trying fallback');
        final fallback = await _refreshModelAndRetry(apiKey);
        if (fallback != null) {
          await DebugLogger.instance.logGemini('Retrying with fallback model', data: {'model': fallback});
          final gen = GenerativeModel(apiKey: apiKey, model: fallback);
          return await gen.generateContent([Content.text(prompt)]);
        }
      }
      rethrow;
    }
  }

  /// List models from Gemini API, pick latest flash model by name pattern.
  Future<String?> getLatestFlashModel(String apiKey) async {
    try {
      final url = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models?key=${Uri.encodeComponent(apiKey)}',
      );
      final response = await http.get(url);
      if (response.statusCode != 200) return null;
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final list = json['models'] as List<dynamic>?;
      if (list == null || list.isEmpty) return null;

      final flashModels = <String>[];
      for (final m in list) {
        final map = m as Map<String, dynamic>;
        final name = map['name'] as String? ?? '';
        if (name.contains('flash') && name.contains('gemini')) {
          flashModels.add(name.replaceFirst('models/', ''));
        }
      }
      if (flashModels.isEmpty) return null;
      flashModels.sort((a, b) => b.compareTo(a));
      return flashModels.first;
    } catch (e) {
      print('Gemini listModels error: $e');
      return null;
    }
  }

  Future<String?> _refreshModelAndRetry(String apiKey) async {
    final latest = await getLatestFlashModel(apiKey);
    if (latest != null) {
      await _appState.setGeminiModel(latest);
      return latest;
    }
    return null;
  }
}

class GeminiVerifyResult {
  final bool success;
  final String? error;
  final String? modelUsed;
  final bool isModelError;

  GeminiVerifyResult({
    required this.success,
    this.error,
    this.modelUsed,
    this.isModelError = false,
  });
}
