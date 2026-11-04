// lib/language_selector_widget.dart
import 'package:flutter/material.dart';
import '../language_config.dart';

class LanguageSelectorWidget extends StatelessWidget {
  final LanguageConfig config;
  final Function(String) onLanguageChanged;

  const LanguageSelectorWidget({
    Key? key,
    required this.config,
    required this.onLanguageChanged,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return DropdownButton<String>(
      value: config.selectedLanguageCode,
      items: LanguageConfig.supportedLanguages.entries.map((entry) {
        return DropdownMenuItem<String>(
          value: entry.key,
          child: Text(entry.value),
        );
      }).toList(),
      onChanged: (String? newCode) {
        if (newCode != null) {
          onLanguageChanged(newCode);
        }
      },
    );
  }
}