import 'dart:convert';
import 'package:http/http.dart' as http;

class NormalizationResult {
  final String originalText;
  final String normalizedText;
  final Map<String, String> replacements;
  final bool usedAi;

  const NormalizationResult({
    required this.originalText,
    required this.normalizedText,
    required this.replacements,
    this.usedAi = false,
  });
}

class AbbreviationNormalizer {
  static const String _apiKey = String.fromEnvironment('GEMINI_API_KEY');
  static const String _model = 'gemini-3.5-flash-lite';

  /// Sends raw chat text to Gemini to analyze slang & abbreviations without local maps.
  static Future<NormalizationResult> normalizeWithAi(String input) async {
    final trimmed = input.trim();
    if (trimmed.isEmpty) {
      return const NormalizationResult(
        originalText: '',
        normalizedText: '',
        replacements: {},
        usedAi: false,
      );
    }

    if (_apiKey.isEmpty) {
      throw StateError(
        'Missing GEMINI_API_KEY. Run with --dart-define=GEMINI_API_KEY=your_key',
      );
    }

    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$_model:generateContent?key=$_apiKey',
    );

    final body = {
      'system_instruction': {
        'parts': [
          {
            'text':
                'You are a multilingual chat normalization agent for Malaysian '
                'text (Malay, English, Manglish, Mandarin/Pinyin shorthand). '
                'Expand abbreviations and slang into clear standard phrasing while '
                'preserving meaning. Do not invent facts. Return ONLY JSON matching '
                '{"normalizedText": "...", "replacements": {"short": "expanded"}}.'
          }
        ]
      },
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': trimmed}
          ]
        }
      ],
      'generationConfig': {
        'temperature': 0.1,
        'responseMimeType': 'application/json',
      }
    };

    final response = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Gemini API error (${response.statusCode}): ${response.body}',
      );
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final candidates = decoded['candidates'] as List<dynamic>? ?? [];
    if (candidates.isEmpty) {
      throw Exception('Gemini returned no candidates.');
    }

    final content = candidates.first['content'] as Map<String, dynamic>?;
    final parts = content?['parts'] as List<dynamic>? ?? [];
    final rawText = parts.isNotEmpty ? (parts.first['text']?.toString() ?? '') : '';
    if (rawText.isEmpty) {
      throw Exception('Gemini returned an empty normalization payload.');
    }

    final parsed = jsonDecode(rawText) as Map<String, dynamic>;
    final normalized = (parsed['normalizedText']?.toString() ?? trimmed).trim();
    final rawReplacements =
        (parsed['replacements'] as Map<String, dynamic>?) ?? const {};

    final replacements = <String, String>{};
    rawReplacements.forEach((k, v) {
      final key = k.toString().trim();
      final val = v.toString().trim();
      if (key.isNotEmpty && val.isNotEmpty) {
        replacements[key] = val;
      }
    });

    return NormalizationResult(
      originalText: input,
      normalizedText: normalized,
      replacements: replacements,
      usedAi: true,
    );
  }
}