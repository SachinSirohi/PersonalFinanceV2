/// AI Provider types supported by the app
enum AIProvider {
  gemini('Gemini', 'Google Gemini', 'Free tier available, good quality'),
  openai('OpenAI', 'OpenAI GPT', 'High quality, paid'),
  claude('Claude', 'Anthropic Claude', 'High quality, paid'),
  groq('Groq', 'Groq (Lightning Fast)', 'Fast inference, affordable'),
  ollama('Ollama', 'Ollama (Local)', 'Free, runs on your device/network'),
  customOpenAI('Custom OpenAI', 'Custom OpenAI-compatible API', 'Self-hosted or other providers');

  final String id;
  final String displayName;
  final String description;

  const AIProvider(this.id, this.displayName, this.description);

  static AIProvider fromId(String id) {
    return AIProvider.values.firstWhere(
      (p) => p.id == id,
      orElse: () => AIProvider.gemini,
    );
  }
}

/// Configuration for AI provider
class AIProviderConfig {
  final AIProvider provider;
  final String? apiKey;
  final String? model;
  final String? baseUrl; // For custom/Ollama
  final Map<String, String>? headers; // For custom authentication
  final bool verified;

  const AIProviderConfig({
    required this.provider,
    this.apiKey,
    this.model,
    this.baseUrl,
    this.headers,
    this.verified = false,
  });

  AIProviderConfig copyWith({
    AIProvider? provider,
    String? apiKey,
    String? model,
    String? baseUrl,
    Map<String, String>? headers,
    bool? verified,
  }) {
    return AIProviderConfig(
      provider: provider ?? this.provider,
      apiKey: apiKey ?? this.apiKey,
      model: model ?? this.model,
      baseUrl: baseUrl ?? this.baseUrl,
      headers: headers ?? this.headers,
      verified: verified ?? this.verified,
    );
  }

  Map<String, dynamic> toJson() => {
        'provider': provider.id,
        'apiKey': apiKey,
        'model': model,
        'baseUrl': baseUrl,
        'headers': headers,
        'verified': verified,
      };

  factory AIProviderConfig.fromJson(Map<String, dynamic> json) {
    return AIProviderConfig(
      provider: AIProvider.fromId(json['provider'] as String? ?? 'gemini'),
      apiKey: json['apiKey'] as String?,
      model: json['model'] as String?,
      baseUrl: json['baseUrl'] as String?,
      headers: json['headers'] != null
          ? Map<String, String>.from(json['headers'] as Map)
          : null,
      verified: json['verified'] as bool? ?? false,
    );
  }

  /// Default model for each provider
  static String getDefaultModel(AIProvider provider) {
    switch (provider) {
      case AIProvider.gemini:
        return 'gemini-2.0-flash-exp';
      case AIProvider.openai:
        return 'gpt-4o-mini';
      case AIProvider.claude:
        return 'claude-3-5-haiku-20241022';
      case AIProvider.groq:
        return 'llama-3.3-70b-versatile';
      case AIProvider.ollama:
        return 'llama3.2';
      case AIProvider.customOpenAI:
        return 'gpt-3.5-turbo'; // Depends on provider
    }
  }

  /// Default base URL for each provider
  static String? getDefaultBaseUrl(AIProvider provider) {
    switch (provider) {
      case AIProvider.groq:
        return 'https://api.groq.com/openai/v1';
      case AIProvider.ollama:
        return 'http://localhost:11434';
      case AIProvider.customOpenAI:
        return 'https://api.openai.com/v1'; // Example
      default:
        return null; // Managed by provider SDK
    }
  }

  /// Whether this provider requires an API key
  static bool requiresApiKey(AIProvider provider) {
    switch (provider) {
      case AIProvider.ollama:
        return false; // Local model
      default:
        return true;
    }
  }

  /// Whether this provider requires a base URL
  static bool requiresBaseUrl(AIProvider provider) {
    switch (provider) {
      case AIProvider.groq:
      case AIProvider.ollama:
      case AIProvider.customOpenAI:
        return true;
      default:
        return false;
    }
  }
}

/// Result of AI provider verification
class AIVerifyResult {
  final bool success;
  final String? error;
  final String? modelUsed;
  final bool isModelError;

  AIVerifyResult({
    required this.success,
    this.error,
    this.modelUsed,
    this.isModelError = false,
  });
}
