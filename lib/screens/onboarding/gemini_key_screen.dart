import 'dart:developer' as developer;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/app_state_service.dart';
import '../../services/gemini_service.dart';
import '../../theme/app_theme.dart';
import 'onboarding_scaffold.dart';
import 'permissions_screen.dart';

/// Onboarding step 4: Gemini API key.
class GeminiKeyScreen extends StatefulWidget {
  const GeminiKeyScreen({super.key});

  @override
  State<GeminiKeyScreen> createState() => _GeminiKeyScreenState();
}

class _GeminiKeyScreenState extends State<GeminiKeyScreen> {
  final _keyController = TextEditingController();
  final _geminiService = GeminiService();
  final _appState = AppStateService();
  bool _isVerifying = false;
  bool _obscureKey = true;
  String? _errorMessage;
  String? _verifyingStatus;
  bool _showHelp = false;

  @override
  void initState() {
    super.initState();
    _loadStoredKey();
  }

  Future<void> _loadStoredKey() async {
    final key = await _appState.getGeminiApiKey();
    if (key != null && key.isNotEmpty && mounted) {
      _keyController.text = key;
    }
  }

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _verifyAndContinue() async {
    final key = _keyController.text.trim();
    if (key.isEmpty) {
      setState(() => _errorMessage = 'Please enter your Gemini API key');
      return;
    }
    developer.log('Starting API key verification', name: 'GeminiKeyScreen');
    setState(() {
      _isVerifying = true;
      _errorMessage = null;
      _verifyingStatus = null;
    });
    final result = await _geminiService.verifyApiKey(
      key,
      onStatus: (message) {
        if (mounted) setState(() => _verifyingStatus = message);
      },
    );
    developer.log('Verification result: success=${result.success}, error=${result.error}', name: 'GeminiKeyScreen');
    if (!mounted) return;
    if (result.success) {
      await _appState.setGeminiApiKey(key);
      await _appState.setGeminiKeyVerified(true);
      if (result.modelUsed != null) await _appState.setGeminiModel(result.modelUsed!);
      await _appState.setOnboardingStep(3);
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const PermissionsScreen()),
        );
      }
      return;
    }
    if (result.isModelError) {
      final fallback = await _geminiService.getLatestFlashModel(key);
      if (fallback != null) {
        final retry = await _geminiService.verifyApiKey(key, model: fallback);
        if (retry.success && mounted) {
          await _appState.setGeminiApiKey(key);
          await _appState.setGeminiKeyVerified(true);
          await _appState.setGeminiModel(fallback);
          await _appState.setOnboardingStep(3);
          if (mounted) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const PermissionsScreen()),
            );
          }
          return;
        }
      }
    }
    setState(() {
      _isVerifying = false;
      _verifyingStatus = null;
      _errorMessage = result.error ?? 'Verification failed';
    });
  }

  @override
  Widget build(BuildContext context) {
    return OnboardingScaffold(
      currentStep: 2,
      totalSteps: AppStateService.onboardingTotalSteps,
      continueLabel: 'Verify and continue',
      continueLoading: _isVerifying,
      continueLoadingLabel: _verifyingStatus,
      onContinue: _isVerifying ? null : _verifyAndContinue,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Gemini API key', style: AppTextStyles.heading1),
          const SizedBox(height: 8),
          Text(
            'We use Google Gemini to analyze your statements. Enter a free API key.',
            style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 24),
          TextFormField(
            controller: _keyController,
            obscureText: _obscureKey,
            decoration: InputDecoration(
              labelText: 'API key',
              hintText: 'AIza...',
              errorText: _errorMessage,
              suffixIcon: IconButton(
                icon: Icon(_obscureKey ? Icons.visibility_off : Icons.visibility, color: AppColors.textTertiary),
                onPressed: () => setState(() => _obscureKey = !_obscureKey),
              ),
            ),
            style: AppTextStyles.body,
            onChanged: (_) => setState(() => _errorMessage = null),
          ),
          const SizedBox(height: 16),
          Material(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: () => setState(() => _showHelp = !_showHelp),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(_showHelp ? Icons.expand_less : Icons.help_outline_rounded, color: AppColors.primary, size: 24),
                    const SizedBox(width: 12),
                    Text('How to get a Gemini API key', style: AppTextStyles.bodyBold),
                  ],
                ),
              ),
            ),
          ),
          if (_showHelp) ...[
            const SizedBox(height: 12),
            _buildHelpContent(),
          ],
        ],
      ),
    );
  }

  Widget _buildHelpContent() {
    const steps = [
      '1. Open Google AI Studio: https://aistudio.google.com/app/apikey',
      '2. Sign in with your Google account.',
      '3. Click "Create API key" and choose or create a project.',
      '4. Copy the key and paste it above. Keep it private.',
    ];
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
          ...steps.map((s) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(s, style: AppTextStyles.caption),
              )),
          GestureDetector(
            onTap: () {
              Clipboard.setData(const ClipboardData(text: 'https://aistudio.google.com/app/apikey'));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Link copied'), behavior: SnackBarBehavior.floating));
            },
            child: Text('Tap to copy link', style: AppTextStyles.caption.copyWith(color: AppColors.primary, decoration: TextDecoration.underline)),
          ),
        ],
      ),
    );
  }
}
