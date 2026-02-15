import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

import '../../models/ai_provider_config.dart';
import '../../services/app_state_service.dart';
import '../../services/ai/ai_service.dart';
import '../../services/ai/gemini_ai_service.dart';
import '../../services/ai/openai_service.dart';
import '../../services/ai/claude_ai_service.dart';
import '../../services/ai/groq_ai_service.dart';
import '../../services/ai/ollama_ai_service.dart';
import '../../services/ai/custom_openai_service.dart';
import '../../services/debug_logger.dart';
import '../../theme/app_theme.dart';
import 'onboarding_scaffold.dart';
import 'permissions_screen.dart';

/// Onboarding step: Configure selected AI provider
class AIConfigScreen extends StatefulWidget {
  final AIProvider provider;

  const AIConfigScreen({super.key, required this.provider});

  @override
  State<AIConfigScreen> createState() => _AIConfigScreenState();
}

class _AIConfigScreenState extends State<AIConfigScreen> {
  final _apiKeyController = TextEditingController();
  final _modelController = TextEditingController();
  final _baseUrlController = TextEditingController();
  final AppStateService _appState = AppStateService();
  
  late final UnifiedAIService _aiService;
  
  bool _isVerifying = false;
  bool _obscureKey = true;
  String? _errorMessage;
  String? _verifyingStatus;
  bool _showAdvanced = false;

  @override
  void initState() {
    super.initState();
    _initializeAIService();
    _loadDefaults();
  }

  void _initializeAIService() {
    _aiService = UnifiedAIService();
    _aiService.registerService(AIProvider.gemini, GeminiAIService());
    _aiService.registerService(AIProvider.openai, OpenAIService());
    _aiService.registerService(AIProvider.claude, ClaudeAIService());
    _aiService.registerService(AIProvider.groq, GroqAIService());
    _aiService.registerService(AIProvider.ollama, OllamaAIService());
    _aiService.registerService(AIProvider.customOpenAI, CustomOpenAIService());
  }

  void _loadDefaults() {
    _modelController.text = AIProviderConfig.getDefaultModel(widget.provider);
    final defaultUrl = AIProviderConfig.getDefaultBaseUrl(widget.provider);
    if (defaultUrl != null) {
      _baseUrlController.text = defaultUrl;
    }
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _modelController.dispose();
    _baseUrlController.dispose();
    super.dispose();
  }

  Future<void> _verifyAndContinue() async {
    if (AIProviderConfig.requiresApiKey(widget.provider) && _apiKeyController.text.trim().isEmpty) {
      setState(() => _errorMessage = 'Please enter your API key');
      return;
    }

    if (AIProviderConfig.requiresBaseUrl(widget.provider) && _baseUrlController.text.trim().isEmpty) {
      setState(() => _errorMessage = 'Please enter the base URL');
      return;
    }

    await DebugLogger.instance.logOnboarding('Starting AI provider verification', data: {
      'provider': widget.provider.id,
      'model': _modelController.text.trim(),
    });

    setState(() {
      _isVerifying = true;
      _errorMessage = null;
      _verifyingStatus = null;
    });

    final config = AIProviderConfig(
      provider: widget.provider,
      apiKey: _apiKeyController.text.trim().isEmpty ? null : _apiKeyController.text.trim(),
      model: _modelController.text.trim().isEmpty ? null : _modelController.text.trim(),
      baseUrl: _baseUrlController.text.trim().isEmpty ? null : _baseUrlController.text.trim(),
      verified: false,
    );

    final result = await _aiService.verifyConfig(
      config,
      onStatus: (message) {
        if (mounted) setState(() => _verifyingStatus = message);
      },
    );

    await DebugLogger.instance.logOnboarding('AI provider verification result', data: {
      'provider': widget.provider.id,
      'success': result.success,
      'error': result.error,
    });

    if (!mounted) return;

    if (result.success) {
      // Save config
      await _appState.saveAIProviderConfig(config.copyWith(
        verified: true,
        model: result.modelUsed ?? config.model,
      ));
      await _appState.setOnboardingStep(4);

      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const PermissionsScreen()),
        );
      }
    } else {
      setState(() {
        _isVerifying = false;
        _verifyingStatus = null;
        _errorMessage = result.error ?? 'Verification failed';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return OnboardingScaffold(
      currentStep: 3,
      totalSteps: AppStateService.onboardingTotalSteps,
      continueLabel: 'Verify and continue',
      continueLoading: _isVerifying,
      continueLoadingLabel: _verifyingStatus,
      onContinue: _isVerifying ? null : _verifyAndContinue,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Configure ${widget.provider.displayName}', style: AppTextStyles.heading1),
          const SizedBox(height: 8),
          Text(
            _getProviderInstructions(),
            style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 24),
          
          // API Key (if required)
          if (AIProviderConfig.requiresApiKey(widget.provider)) ...[
            TextFormField(
              controller: _apiKeyController,
              obscureText: _obscureKey,
              decoration: InputDecoration(
                labelText: 'API Key',
                hintText: _getApiKeyHint(),
                errorText: _errorMessage,
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureKey ? Icons.visibility_off : Icons.visibility,
                    color: AppColors.textTertiary,
                  ),
                  onPressed: () => setState(() => _obscureKey = !_obscureKey),
                ),
              ),
              style: AppTextStyles.body,
              onChanged: (_) => setState(() => _errorMessage = null),
            ),
            const SizedBox(height: 16),
          ],

          // Base URL (if required)
          if (AIProviderConfig.requiresBaseUrl(widget.provider)) ...[
            TextFormField(
              controller: _baseUrlController,
              decoration: InputDecoration(
                labelText: 'Base URL',
                hintText: AIProviderConfig.getDefaultBaseUrl(widget.provider),
                errorText: _errorMessage,
              ),
              style: AppTextStyles.body,
              onChanged: (_) => setState(() => _errorMessage = null),
            ),
            const SizedBox(height: 16),
          ],

          // Advanced settings
          Material(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: () => setState(() => _showAdvanced = !_showAdvanced),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(
                      _showAdvanced ? Icons.expand_less : Icons.tune,
                      color: AppColors.primary,
                      size: 24,
                    ),
                    const SizedBox(width: 12),
                    Text('Advanced settings', style: AppTextStyles.bodyBold),
                  ],
                ),
              ),
            ),
          ),
          
          if (_showAdvanced) ...[
            const SizedBox(height: 16),
            TextFormField(
              controller: _modelController,
              decoration: InputDecoration(
                labelText: 'Model',
                hintText: AIProviderConfig.getDefaultModel(widget.provider),
                helperText: 'Leave empty to use default',
              ),
              style: AppTextStyles.body,
            ),
          ],

          const SizedBox(height: 16),
          _buildHelpSection(),
        ],
      ),
    );
  }

  String _getProviderInstructions() {
    switch (widget.provider) {
      case AIProvider.gemini:
        return 'Enter your Google Gemini API key. Get one for free from Google AI Studio.';
      case AIProvider.openai:
        return 'Enter your OpenAI API key. You can find it in your OpenAI account settings.';
      case AIProvider.claude:
        return 'Enter your Anthropic API key. Get one from the Anthropic Console.';
      case AIProvider.groq:
        return 'Enter your Groq API key. Groq offers lightning-fast inference at affordable prices.';
      case AIProvider.ollama:
        return 'Make sure Ollama is running on your device or network. Enter the URL where Ollama is accessible.';
      case AIProvider.customOpenAI:
        return 'Enter your custom OpenAI-compatible API endpoint and key (if required).';
    }
  }

  String _getApiKeyHint() {
    switch (widget.provider) {
      case AIProvider.gemini:
        return 'AIza...';
      case AIProvider.openai:
        return 'sk-...';
      case AIProvider.claude:
        return 'sk-ant-...';
      case AIProvider.groq:
        return 'gsk_...';
      default:
        return '';
    }
  }

  Widget _buildHelpSection() {
    final helpLinks = _getHelpLinks();
    if (helpLinks.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.help_outline, color: AppColors.primary, size: 20),
              const SizedBox(width: 8),
              Text('How to get started', style: AppTextStyles.bodyBold),
            ],
          ),
          const SizedBox(height: 12),
          ...helpLinks.map((link) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GestureDetector(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: link));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Link copied')),
                    );
                  },
                  child: Row(
                    children: [
                      Icon(Icons.link, size: 16, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          link,
                          style: AppTextStyles.caption.copyWith(
                            color: AppColors.primary,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )),
        ],
      ),
    );
  }

  List<String> _getHelpLinks() {
    switch (widget.provider) {
      case AIProvider.gemini:
        return ['https://aistudio.google.com/app/apikey'];
      case AIProvider.openai:
        return ['https://platform.openai.com/api-keys'];
      case AIProvider.claude:
        return ['https://console.anthropic.com/'];
      case AIProvider.groq:
        return ['https://console.groq.com/keys'];
      case AIProvider.ollama:
        return ['https://ollama.ai/download'];
      case AIProvider.customOpenAI:
        return [];
    }
  }
}

// Extension to save/load AI config
extension AIProviderConfigPersistence on AppStateService {
  static const _keyProvider = 'ai_provider';
  static const _keyProviderConfig = 'ai_provider_config';

  Future<void> saveAIProviderConfig(AIProviderConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyProvider, config.provider.id);
    await prefs.setString(_keyProviderConfig, jsonEncode(config.toJson()));
  }

  Future<AIProviderConfig?> getAIProviderConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final configJson = prefs.getString(_keyProviderConfig);
    if (configJson != null) {
      return AIProviderConfig.fromJson(jsonDecode(configJson));
    }
    return null;
  }
}
