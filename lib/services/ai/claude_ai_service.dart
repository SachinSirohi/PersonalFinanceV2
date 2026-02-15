import 'dart:convert';
import 'package:http/http.dart' as http;

import '../../models/ai_provider_config.dart';
import '../debug_logger.dart';
import 'ai_service.dart';

/// Anthropic Claude provider implementation
class ClaudeAIService implements AIService {
  static const String baseUrl = 'https://api.anthropic.com/v1';
  static const String anthropicVersion = '2023-06-01';

  @override
  Future<AIVerifyResult> verifyConfig(
    AIProviderConfig config, {
    void Function(String message)? onStatus,
  }) async {
    await DebugLogger.instance.logApiCall('Starting Claude verification', data: {
      'model': config.model ?? AIProviderConfig.getDefaultModel(AIProvider.claude),
    });

    if (config.apiKey == null || config.apiKey!.trim().isEmpty) {
      return AIVerifyResult(success: false, error: 'Please enter an API key');
    }

    final model = config.model ?? AIProviderConfig.getDefaultModel(AIProvider.claude);

    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/messages'),
            headers: {
              'x-api-key': config.apiKey!,
              'anthropic-version': anthropicVersion,
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'model': model,
              'max_tokens': 10,
              'messages': [
                {'role': 'user', 'content': 'Say OK'}
              ],
            }),
          )
          .timeout(const Duration(seconds: 15));

      await DebugLogger.instance.logApiCall('Claude verification response', data: {
        'status_code': response.statusCode,
        'response_length': response.body.length,
      });

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        final content = json['content']?[0]?['text'] as String?;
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
        final json = jsonDecode(response.body);
        final error = json['error']?['message'] as String? ?? 'Unknown error';
        return AIVerifyResult(success: false, error: error);
      }
    } catch (e) {
      await DebugLogger.instance.logError('Claude verification failed', data: {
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
    final model = config.model ?? AIProviderConfig.getDefaultModel(AIProvider.claude);

    await DebugLogger.instance.logApiCall('Calling Claude API', data: {
      'model': model,
      'prompt_length': prompt.length,
    });

    final startTime = DateTime.now();

    try {
      final response = await http.post(
        Uri.parse('$baseUrl/messages'),
        headers: {
          'x-api-key': config.apiKey!,
          'anthropic-version': anthropicVersion,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': model,
          'max_tokens': maxTokens ?? 4000,
          'temperature': temperature ?? 0.7,
          'messages': [
            {'role': 'user', 'content': prompt}
          ],
        }),
      );

      final duration = DateTime.now().difference(startTime);

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        final content = json['content']?[0]?['text'] as String? ?? '';

        await DebugLogger.instance.logApiCall('Claude API completed', data: {
          'duration_ms': duration.inMilliseconds,
          'response_length': content.length,
          'raw_response': content.length > 5000
              ? '${content.substring(0, 5000)}... (truncated, full length: ${content.length})'
              : content,
        });

        return content;
      } else {
        final json = jsonDecode(response.body);
        final error = json['error']?['message'] as String? ?? 'Unknown error';
        throw Exception('Claude API error: $error');
      }
    } catch (e) {
      final duration = DateTime.now().difference(startTime);
      await DebugLogger.instance.logError('Claude API failed', data: {
        'duration_ms': duration.inMilliseconds,
        'error': e.toString(),
      });
      rethrow;
    }
  }

  @override
  Future<List<String>> getAvailableModels(AIProviderConfig config) async {
    // Return common Claude models
    return [
      'claude-3-5-sonnet-20241022',
      'claude-3-5-haiku-20241022',
      'claude-3-opus-20240229',
    ];
  }
}
