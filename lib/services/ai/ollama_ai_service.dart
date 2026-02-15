import 'dart:convert';
import 'package:http/http.dart' as http;

import '../../models/ai_provider_config.dart';
import '../debug_logger.dart';
import 'ai_service.dart';

/// Ollama (local LLM) provider implementation
class OllamaAIService implements AIService {
  @override
  Future<AIVerifyResult> verifyConfig(
    AIProviderConfig config, {
    void Function(String message)? onStatus,
  }) async {
    final baseUrl = config.baseUrl ?? AIProviderConfig.getDefaultBaseUrl(AIProvider.ollama)!;
    final model = config.model ?? AIProviderConfig.getDefaultModel(AIProvider.ollama);

    await DebugLogger.instance.logApiCall('Starting Ollama verification', data: {
      'base_url': baseUrl,
      'model': model,
    });

    try {
      // Check if Ollama is running
      final response = await http
          .get(Uri.parse('$baseUrl/api/tags'))
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        final models = json['models'] as List?;
        if (models == null || models.isEmpty) {
          return AIVerifyResult(
            success: false,
            error: 'Ollama is running but no models are installed. Run: ollama pull $model',
          );
        }

        // Check if the specified model exists
        final modelExists = models.any((m) => m['name'].toString().startsWith(model));
        if (!modelExists) {
          return AIVerifyResult(
            success: false,
            error: 'Model "$model" not found. Available: ${models.map((m) => m['name']).join(', ')}',
            isModelError: true,
          );
        }

        // Test generation
        final testResponse = await http.post(
          Uri.parse('$baseUrl/api/generate'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'model': model,
            'prompt': 'Say OK',
            'stream': false,
          }),
        ).timeout(const Duration(seconds: 30));

        if (testResponse.statusCode == 200) {
          final testJson = jsonDecode(testResponse.body);
          final content = testJson['response'] as String?;
          if (content != null && content.isNotEmpty) {
            return AIVerifyResult(success: true, modelUsed: model);
          }
        }
      }

      return AIVerifyResult(
        success: false,
        error: 'Could not connect to Ollama at $baseUrl. Make sure Ollama is running.',
      );
    } catch (e) {
      await DebugLogger.instance.logError('Ollama verification failed', data: {
        'error': e.toString(),
      });
      return AIVerifyResult(
        success: false,
        error: 'Connection error: ${e.toString()}. Is Ollama running at $baseUrl?',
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
    final baseUrl = config.baseUrl ?? AIProviderConfig.getDefaultBaseUrl(AIProvider.ollama)!;
    final model = config.model ?? AIProviderConfig.getDefaultModel(AIProvider.ollama);

    await DebugLogger.instance.logApiCall('Calling Ollama API', data: {
      'base_url': baseUrl,
      'model': model,
      'prompt_length': prompt.length,
    });

    final startTime = DateTime.now();

    try {
      final response = await http.post(
        Uri.parse('$baseUrl/api/generate'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'model': model,
          'prompt': prompt,
          'stream': false,
          'options': {
            if (temperature != null) 'temperature': temperature,
            if (maxTokens != null) 'num_predict': maxTokens,
          },
        }),
      );

      final duration = DateTime.now().difference(startTime);

      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        final content = json['response'] as String? ?? '';

        await DebugLogger.instance.logApiCall('Ollama API completed', data: {
          'duration_ms': duration.inMilliseconds,
          'response_length': content.length,
          'raw_response': content.length > 5000
              ? '${content.substring(0, 5000)}... (truncated, full length: ${content.length})'
              : content,
        });

        return content;
      } else {
        throw Exception('Ollama API error: ${response.body}');
      }
    } catch (e) {
      final duration = DateTime.now().difference(startTime);
      await DebugLogger.instance.logError('Ollama API failed', data: {
        'duration_ms': duration.inMilliseconds,
        'error': e.toString(),
      });
      rethrow;
    }
  }

  @override
  Future<List<String>> getAvailableModels(AIProviderConfig config) async {
    final baseUrl = config.baseUrl ?? AIProviderConfig.getDefaultBaseUrl(AIProvider.ollama)!;

    try {
      final response = await http.get(Uri.parse('$baseUrl/api/tags'));
      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        final models = json['models'] as List?;
        if (models != null) {
          return models.map((m) => m['name'] as String).toList();
        }
      }
    } catch (e) {
      await DebugLogger.instance.logError('Failed to get Ollama models', data: {
        'error': e.toString(),
      });
    }

    // Return default models if fetch fails
    return ['llama3.2', 'llama3.1', 'mistral', 'phi'];
  }
}
