import 'dart:convert';
import 'package:http/http.dart' as http;

import '../../models/ai_provider_config.dart';
import '../debug_logger.dart';
import 'ai_service.dart';

/// Groq provider implementation (OpenAI-compatible, lightning fast)
class GroqAIService implements AIService {
  static const String baseUrl = 'https://api.groq.com/openai/v1';

  @override
  Future<AIVerifyResult> verifyConfig(
    AIProviderConfig config, {
    void Function(String message)? onStatus,
  }) async {
    await DebugLogger.instance.logApiCall('Starting Groq verification', data: {
      'model': config.model ?? AIProviderConfig.getDefaultModel(AIProvider.groq),
    });

    if (config.apiKey == null || config.apiKey!.trim().isEmpty) {
      return AIVerifyResult(success: false, error: 'Please enter an API key');
    }

    final model = config.model ?? AIProviderConfig.getDefaultModel(AIProvider.groq);

    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/chat/completions'),
            headers: {
              'Authorization': 'Bearer ${config.apiKey}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'model': model,
              'messages': [
                {'role': 'user', 'content': 'Say OK'}
              ],
              'max_tokens': 10,
            }),
          )
          .timeout(const Duration(seconds: 15));

      await DebugLogger.instance.logApiCall('Groq verification response', data: {
        'status_code': response.statusCode,
        'response_length': response.body.length,
      });

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        final content = json['choices']?[0]?['message']?['content'] as String?;
        if (content != null && content.isNotEmpty) {
          return AIVerifyResult(success: true, modelUsed: model);
        }
        return AIVerifyResult(success: false, error: 'Empty response from API');
      } else if (response.statusCode == 401) {
        return AIVerifyResult(success: false, error: 'Invalid API key');
      } else if (response.statusCode == 429) {
        return AIVerifyResult(
            success: false, error: 'Rate limit exceeded. Please try again later.');
      } else if (response.statusCode == 404) {
        return AIVerifyResult(
            success: false, error: 'Model not found: $model', isModelError: true);
      } else {
        try {
          final json = jsonDecode(response.body);
          final error = json['error']?['message'] as String? ?? 'Unknown error';
          return AIVerifyResult(success: false, error: error);
        } catch (e) {
          return AIVerifyResult(success: false, error: 'HTTP ${response.statusCode}');
        }
      }
    } catch (e) {
      await DebugLogger.instance.logError('Groq verification failed', data: {
        'error': e.toString(),
      });
      return AIVerifyResult(success: false, error: e.toString());
    }
  }

  @override
  Future<String> generateContent({
    required AIProviderConfig config,
    required String prompt,
    int? maxTokens,
    double? temperature,
  }) async {
    final model = config.model ?? AIProviderConfig.getDefaultModel(AIProvider.groq);

    await DebugLogger.instance.logApiCall('Calling Groq API', data: {
      'model': model,
      'prompt_length': prompt.length,
    });

    final startTime = DateTime.now();

    try {
      final response = await http.post(
        Uri.parse('$baseUrl/chat/completions'),
        headers: {
          'Authorization': 'Bearer ${config.apiKey}',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': model,
          'messages': [
            {'role': 'user', 'content': prompt}
          ],
          'max_tokens': maxTokens ?? 4000,
          'temperature': temperature ?? 0.7,
        }),
      );

      final duration = DateTime.now().difference(startTime);

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        final content = json['choices']?[0]?['message']?['content'] as String? ?? '';

        await DebugLogger.instance.logApiCall('Groq API completed', data: {
          'duration_ms': duration.inMilliseconds,
          'response_length': content.length,
          'raw_response': content.length > 5000
              ? '${content.substring(0, 5000)}... (truncated, full length: ${content.length})'
              : content,
        });

        return content;
      } else {
        try {
          final json = jsonDecode(response.body);
          final error = json['error']?['message'] as String? ?? 'Unknown error';
          throw Exception('Groq API error: $error');
        } catch (e) {
          throw Exception('HTTP ${response.statusCode}: ${response.body}');
        }
      }
    } catch (e) {
      final duration = DateTime.now().difference(startTime);
      await DebugLogger.instance.logError('Groq API failed', data: {
        'duration_ms': duration.inMilliseconds,
        'error': e.toString(),
      });
      rethrow;
    }
  }

  @override
  Future<List<String>> getAvailableModels(AIProviderConfig config) async {
    // Return Groq's available models
    return [
      'llama-3.3-70b-versatile',
      'llama-3.1-70b-versatile',
      'llama-3.1-8b-instant',
      'mixtral-8x7b-32768',
      'gemma2-9b-it',
    ];
  }
}
