import 'package:flutter/material.dart';

import '../../services/app_state_service.dart';
import '../../services/currency_service.dart';
import '../../theme/app_theme.dart';
import 'app_info_screen.dart';
import 'onboarding_scaffold.dart';

/// Onboarding step 2: user selects country; we set preferred currency.
class CountrySelectScreen extends StatefulWidget {
  const CountrySelectScreen({super.key});

  @override
  State<CountrySelectScreen> createState() => _CountrySelectScreenState();
}

class _CountrySelectScreenState extends State<CountrySelectScreen> {
  final AppStateService _appState = AppStateService();
  final CurrencyService _currencyService = CurrencyService();
  String? _selectedCountry;
  String _search = '';
  static const List<MapEntry<String, String>> _popular = [
    MapEntry('India', 'INR'),
    MapEntry('United Arab Emirates', 'AED'),
    MapEntry('United States', 'USD'),
    MapEntry('United Kingdom', 'GBP'),
    MapEntry('Germany', 'EUR'),
    MapEntry('France', 'EUR'),
  ];
  static const List<MapEntry<String, String>> _all = [
    MapEntry('India', 'INR'),
    MapEntry('United Arab Emirates', 'AED'),
    MapEntry('United States', 'USD'),
    MapEntry('United Kingdom', 'GBP'),
    MapEntry('Germany', 'EUR'),
    MapEntry('France', 'EUR'),
    MapEntry('Saudi Arabia', 'AED'),
    MapEntry('Singapore', 'USD'),
    MapEntry('Australia', 'USD'),
    MapEntry('Canada', 'USD'),
    MapEntry('Japan', 'USD'),
    MapEntry('Spain', 'EUR'),
    MapEntry('Italy', 'EUR'),
    MapEntry('Netherlands', 'EUR'),
    MapEntry('Switzerland', 'EUR'),
  ];

  List<MapEntry<String, String>> get _filtered {
    if (_search.trim().isEmpty) return _popular + _all.where((e) => !_popular.any((p) => p.key == e.key)).toList();
    final q = _search.toLowerCase();
    return _all.where((e) => e.key.toLowerCase().contains(q)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final list = _filtered;
    return OnboardingScaffold(
      currentStep: 0,
      totalSteps: AppStateService.onboardingTotalSteps,
      continueLabel: 'Continue',
      showBackButton: false,
      onContinue: _selectedCountry == null ? null : _continue,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Select your country', style: AppTextStyles.heading1),
          const SizedBox(height: 8),
          Text(
            'We\'ll set your preferred currency for the app.',
            style: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 24),
          TextField(
            onChanged: (v) => setState(() => _search = v),
            style: AppTextStyles.body,
            decoration: InputDecoration(
              hintText: 'Search country',
              prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textTertiary),
              filled: true,
              fillColor: AppColors.inputFill,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 320,
            child: ListView.builder(
              itemCount: list.length,
              itemBuilder: (context, i) {
                final e = list[i];
                final selected = _selectedCountry == e.key;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: selected ? AppColors.primary.withValues(alpha: 0.2) : AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      onTap: () => setState(() => _selectedCountry = e.key),
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        child: Row(
                          children: [
                            Expanded(child: Text(e.key, style: AppTextStyles.bodyBold)),
                            Text(e.value, style: AppTextStyles.caption),
                            if (selected) const SizedBox(width: 8),
                            if (selected) const Icon(Icons.check_rounded, color: AppColors.primary, size: 22),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _continue() async {
    if (_selectedCountry == null) return;
    final entry = _all.firstWhere((e) => e.key == _selectedCountry, orElse: () => const MapEntry('India', 'INR'));
    await _appState.setUserCountry(entry.key);
    if (CurrencyService.supportedCurrencies.contains(entry.value)) {
      await _currencyService.setPreferredCurrency(entry.value);
    }
    await _appState.setOnboardingStep(1);
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const AppInfoScreen()),
    );
  }
}
