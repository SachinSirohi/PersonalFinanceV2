import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/app_state_service.dart';
import '../services/gemini_service.dart';
import 'login_screen.dart';

class GeminiSetupScreen extends StatefulWidget {
  /// When true (e.g. opened from Settings), on success pop instead of going to Login.
  final bool fromSettings;

  const GeminiSetupScreen({super.key, this.fromSettings = false});

  @override
  State<GeminiSetupScreen> createState() => _GeminiSetupScreenState();
}

class _GeminiSetupScreenState extends State<GeminiSetupScreen> {
  final _keyController = TextEditingController();
  final _geminiService = GeminiService();
  final _appState = AppStateService();

  bool _isVerifying = false;
  bool _obscureKey = true;
  String? _errorMessage;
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

    setState(() {
      _isVerifying = true;
      _errorMessage = null;
    });

    final result = await _geminiService.verifyApiKey(key);

    if (!mounted) return;

    if (result.success) {
      await _appState.setGeminiApiKey(key);
      await _appState.setGeminiKeyVerified(true);
      if (result.modelUsed != null) {
        await _appState.setGeminiModel(result.modelUsed!);
      }
      if (widget.fromSettings && mounted) {
        Navigator.pop(context);
        return;
      }
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => const LoginScreen(),
          ),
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
          if (widget.fromSettings) {
            Navigator.pop(context);
            return;
          }
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => const LoginScreen(),
            ),
          );
          return;
        }
      }
    }

    setState(() {
      _isVerifying = false;
      _errorMessage = result.error ?? 'Verification failed';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF0F0F23),
              Color(0xFF1A1A2E),
              Color(0xFF16213E),
            ],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 24),
                IconButton(
                  icon: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A1A2E),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.arrow_back_ios_rounded,
                        color: Colors.white, size: 20),
                  ),
                  onPressed: () => Navigator.maybePop(context),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Gemini API key',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'We use Google Gemini to analyze your statements. Enter a free API key below.',
                  style: TextStyle(color: Colors.grey[400], fontSize: 15),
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
                      icon: Icon(
                        _obscureKey ? Icons.visibility_off : Icons.visibility,
                        color: Colors.grey[400],
                      ),
                      onPressed: () =>
                          setState(() => _obscureKey = !_obscureKey),
                    ),
                  ),
                  style: const TextStyle(color: Colors.white),
                  onChanged: (_) => setState(() => _errorMessage = null),
                ),
                const SizedBox(height: 16),
                InkWell(
                  onTap: () => setState(() => _showHelp = !_showHelp),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A1A2E),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF3D3D5C)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _showHelp ? Icons.expand_less : Icons.help_outline_rounded,
                          color: const Color(0xFF6366F1),
                          size: 24,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'How to get a Gemini API key',
                          style: TextStyle(
                            color: Colors.grey[300],
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_showHelp) ...[
                  const SizedBox(height: 12),
                  _buildHelpContent(),
                ],
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isVerifying ? null : _verifyAndContinue,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF6366F1),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _isVerifying
                        ? const SizedBox(
                            height: 24,
                            width: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          )
                        : const Text('Verify and continue'),
                  ),
                ),
                const SizedBox(height: 48),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHelpContent() {
    const steps = [
      '1. Open Google AI Studio: https://aistudio.google.com/app/apikey',
      '2. Sign in with your Google account.',
      '3. Click “Create API key” and choose or create a project.',
      '4. Copy the key and paste it above. Keep it private.',
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A2E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF3D3D5C)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ...steps.map(
            (s) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                s,
                style: TextStyle(color: Colors.grey[300], fontSize: 13),
              ),
            ),
          ),
          GestureDetector(
            onTap: () {
              Clipboard.setData(
                const ClipboardData(text: 'https://aistudio.google.com/app/apikey'),
              );
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Link copied'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            child: Text(
              'Tap to copy link',
              style: TextStyle(
                color: const Color(0xFF6366F1),
                fontSize: 12,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
