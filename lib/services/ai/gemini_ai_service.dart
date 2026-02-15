import 'package:google_generative_ai/google_generative_ai.dart';
import 'dart:developer' as developer;

import '../../models/ai_provider_config.dart';
import '../debug_logger.dart';
import 'ai_service.dart';

/// Gemini AI provider implementation
class GeminiAIService implements AIService {
  @override
  Future<AIVerifyResult> verifyConfig(
    AIProviderConfig config, {
    void Function(String message)? onStatus,
  }) async {
    await DebugLogger.instance.logGemini('Starting Gemini verification', data: {
      'model': config.model ?? AIProviderConfig.getDefaultModel(AIProvider.gemini),
    });

    if (config.apiKey == null || config.apiKey!.trim().isEmpty) {
      return AIVerifyResult(success: false, error: 'Please enter an API key');
    }

    final modelName = config.model ?? AIProviderConfig.getDefaultModel(AIProvider.gemini);

    Future<AIVerifyResult> doVerify() async {
      await DebugLogger.instance.logGemini('Calling Gemini verification API');
      final startTime = DateTime.now();

      try {
        final gen = GenerativeModel(apiKey: config.apiKey!.trim(), model: modelName);
        final response = await gen
            .generateContent([Content.text('Say OK')])
            .timeout(const Duration(seconds: 15));

        final duration = DateTime.now().difference(startTime);
        final text = response.text?.trim();

        await DebugLogger.instance.logGemini('Gemini verification completed', data: {
          'duration_ms': duration.inMilliseconds,
          'response_length': text?.length ?? 0,
        });

        if (text != null && text.isNotEmpty) {
          return AIVerifyResult(success: true, modelUsed: modelName);
        }

        return AIVerifyResult(success: false, error: 'Empty response from API');
      } catch (e) {
        final duration = DateTime.now().difference(startTime);
        await DebugLogger.instance.logError('Gemini verification failed', data: {
          'duration_ms': duration.inMilliseconds,
          'exception': e.toString(),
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
      final isModelError =
          msg.contains('404') || msg.contains('not found') || msg.contains('Invalid model');

      await DebugLogger.instance.logError('Gemini verification error', data: {
        'error_message': msg,
        'is_quota_error': isQuota,
        'is_model_error': isModelError,
      });

      if (isQuota) {
        onStatus?.call('Rate limit hit. Retrying in 1 minute…');
        await Future<void>.delayed(const Duration(seconds: 60));

        try {
          final retryResult = await doVerify();
          if (retryResult.success) return retryResult;
        } catch (e2) {
          return AIVerifyResult(
            success: false,
            error:
                'Quota or rate limit. Wait a few minutes and try again. If quota shows available, try again later.',
            isModelError: false,
          );
        }
        return AIVerifyResult(
          success: false,
          error: 'Quota or rate limit. Wait a few minutes and try again.',
          isModelError: false,
        );
      }

      return AIVerifyResult(
        success: false,
        error: msg.length > 120 ? '${msg.substring(0, 120)}...' : msg,
        isModelError: isModelError,
      );
    }
  }

  @override
  Future<String> generateContent({
    required AIProviderConfig config,
    required String prompt,
    int? maxTokens,
    double? temperature,
  }) async {
    final model = config.model ?? AIProviderConfig.getDefaultModel(AIProvider.gemini);

    await DebugLogger.instance.logGemini('Calling Gemini generateContent', data: {
      'model': model,
      'prompt_length': prompt.length,
    });

    final startTime = DateTime.now();

    try {
      final gen = GenerativeModel(apiKey: config.apiKey!, model: model);
      final response = await gen.generateContent([Content.text(prompt)]);

      final duration = DateTime.now().difference(startTime);
      final responseText = response.text ?? '';

      await DebugLogger.instance.logGemini('Gemini generateContent completed', data: {
        'duration_ms': duration.inMilliseconds,
        'response_length': responseText.length,
        'raw_response': responseText.length > 5000
            ? '${responseText.substring(0, 5000)}... (truncated, full length: ${responseText.length})'
            : responseText,
      });

      return responseText;
    } catch (e) {
      final duration = DateTime.now().difference(startTime);
      await DebugLogger.instance.logError('Gemini generateContent failed', data: {
        'duration_ms': duration.inMilliseconds,
        'error': e.toString(),
      });
      rethrow;
    }
  }

  @override
  Future<List<String>> getAvailableModels(AIProviderConfig config) async {
    // Return common Gemini models
    return [
      'gemini-2.0-flash-exp',
      'gemini-1.5-flash',
      'gemini-1.5-pro',
    ];
  }
}
