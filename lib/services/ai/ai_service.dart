import '../../models/ai_provider_config.dart';

/// Abstract interface for AI providers
abstract class AIService {
  /// Verify that the configuration works with a simple test call
  Future<AIVerifyResult> verifyConfig(
    AIProviderConfig config, {
    void Function(String message)? onStatus,
  });

  /// Generate content from a prompt
  Future<String> generateContent({
    required AIProviderConfig config,
    required String prompt,
    int? maxTokens,
    double? temperature,
  });

  /// Get available models for this provider (if supported)
  Future<List<String>> getAvailableModels(AIProviderConfig config);
}

/// AI service that routes to the appropriate provider
class UnifiedAIService {
  final Map<AIProvider, AIService> _services = {};

  void registerService(AIProvider provider, AIService service) {
    _services[provider] = service;
  }

  AIService _getService(AIProvider provider) {
    final service = _services[provider];
    if (service == null) {
      throw Exception('No service registered for provider: ${provider.displayName}');
    }
    return service;
  }

  Future<AIVerifyResult> verifyConfig(
    AIProviderConfig config, {
    void Function(String message)? onStatus,
  }) {
    return _getService(config.provider).verifyConfig(config, onStatus: onStatus);
  }

  Future<String> generateContent({
    required AIProviderConfig config,
    required String prompt,
    int? maxTokens,
    double? temperature,
  }) {
    return _getService(config.provider).generateContent(
      config: config,
      prompt: prompt,
      maxTokens: maxTokens,
      temperature: temperature,
    );
  }

  Future<List<String>> getAvailableModels(AIProviderConfig config) {
    return _getService(config.provider).getAvailableModels(config);
  }
}
