import 'dart:convert';
import 'package:http/http.dart' as http;

import '../../models/ai_provider_config.dart';
import '../debug_logger.dart';
import 'ai_service.dart';

/// Custom OpenAI-compatible API provider (for self-hosted or other providers)
class CustomOpenAIService implements AIService {
  @override
  Future<AIVerifyResult> verifyConfig(
    AIProviderConfig config, {
    void Function(String message)? onStatus,
  }) async {
    if (config.baseUrl == null || config.baseUrl!.trim().isEmpty) {
      return AIVerifyResult(success: false, error: 'Please enter the API base URL');
    }

    final baseUrl = config.baseUrl!.trim();
    final model = config.model ?? AIProviderConfig.getDefaultModel(AIProvider.customOpenAI);

    await DebugLogger.instance.logApiCall('Starting custom API verification', data: {
      'base_url': baseUrl,
      'model': model,
      'has_api_key': config.apiKey != null && config.apiKey!.isNotEmpty,
    });

    try {
      final headers = <String, String>{
        'Content-Type': 'application/json',
      };

      // Add API key if provided
      if (config.apiKey != null && config.apiKey!.isNotEmpty) {
        headers['Authorization'] = 'Bearer ${config.apiKey}';
      }

      // Add custom headers if provided
      if (config.headers != null) {
        headers.addAll(config.headers!);
      }

      final response = await http
          .post(
            Uri.parse('$baseUrl/chat/completions'),
            headers: headers,
            body: jsonEncode({
              'model': model,
              'messages': [
                {'role': 'user', 'content': 'Say OK'}
              ],
              'max_tokens': 10,
            }),
          )
          .timeout(const Duration(seconds: 15));

      await DebugLogger.instance.logApiCall('Custom API verification response', data: {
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
      } else if (response.statusCode == 401 || response.statusCode == 403) {
        return AIVerifyResult(success: false, error: 'Authentication failed. Check API key.');
      } else if (response.statusCode == 404) {
        return AIVerifyResult(
          success: false,
          error: 'Endpoint not found. Check the base URL.',
          isModelError: true,
        );
      } else {
        try {
          final json = jsonDecode(response.body);
          final error = json['error']?['message'] as String? ?? 'Unknown error';
          return AIVerifyResult(success: false, error: error);
        } catch (e) {
          return AIVerifyResult(
            success: false,
            error: 'HTTP ${response.statusCode}: ${response.body}',
          );
        }
      }
    } catch (e) {
      await DebugLogger.instance.logError('Custom API verification failed', data: {
        'error': e.toString(),
      });
      return AIVerifyResult(
        success: false,
        error: 'Connection error: ${e.toString()}',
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
    final baseUrl = config.baseUrl!.trim();
    final model = config.model ?? AIProviderConfig.getDefaultModel(AIProvider.customOpenAI);

    await DebugLogger.instance.logApiCall('Calling custom API', data: {
      'base_url': baseUrl,
      'model': model,
      'prompt_length': prompt.length,
    });

    final startTime = DateTime.now();

    try {
      final headers = <String, String>{
        'Content-Type': 'application/json',
      };

      if (config.apiKey != null && config.apiKey!.isNotEmpty) {
        headers['Authorization'] = 'Bearer ${config.apiKey}';
      }

      if (config.headers != null) {
        headers.addAll(config.headers!);
      }

      final response = await http.post(
        Uri.parse('$baseUrl/chat/completions'),
        headers: headers,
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

        await DebugLogger.instance.logApiCall('Custom API completed', data: {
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
          throw Exception('Custom API error: $error');
        } catch (e) {
          throw Exception('HTTP ${response.statusCode}: ${response.body}');
        }
      }
    } catch (e) {
      final duration = DateTime.now().difference(startTime);
      await DebugLogger.instance.logError('Custom API failed', data: {
        'duration_ms': duration.inMilliseconds,
        'error': e.toString(),
      });
      rethrow;
    }
  }

  @override
  Future<List<String>> getAvailableModels(AIProviderConfig config) async {
    // For custom providers, we can't know what models are available
    // Return some common defaults
    return [
      'gpt-3.5-turbo',
      'gpt-4',
      'gpt-4-turbo',
      'custom-model',
    ];
  }
}
