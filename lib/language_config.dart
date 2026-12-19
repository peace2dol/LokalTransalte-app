// lib/language_config.dart
import 'package:flutter/material.dart';

class LanguageConfig extends ChangeNotifier {
  // Map of supported target languages
  static const Map<String, String> supportedLanguages = {
    'en': 'English',
    'ms': 'Malay',
    'zh': 'Mandarin',
  };

  String _selectedLanguageCode = 'ms'; // Default target language

  String get selectedLanguageCode => _selectedLanguageCode;
  String get selectedLanguageName => supportedLanguages[_selectedLanguageCode] ?? 'Malay';

  void setLanguage(String languageCode) {
    if (supportedLanguages.containsKey(languageCode)) {
      _selectedLanguageCode = languageCode;
      notifyListeners(); // Reflects updates to the UI
    }
  }
}