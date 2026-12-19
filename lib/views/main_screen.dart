import 'dart:async';
import 'package:flutter/material.dart';
import '../abbreviation_normalizer.dart';
import '../contextual_translator.dart';
import '../language_config.dart';
import '../widgets/language_selector_widget.dart';

class DetectedLanguageResult {
  final String label;
  final String code;
  final String details;

  const DetectedLanguageResult({
    required this.label,
    required this.code,
    required this.details,
  });
}

class MainScreen extends StatefulWidget {
  const MainScreen({Key? key}) : super(key: key);

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  final TextEditingController _textController = TextEditingController();
  final LanguageConfig _languageConfig = LanguageConfig();

  String _normalizedText = '';
  List<String> _replacementBadges = [];

  Timer? _debounce;
  bool _isNormalizing = false;
  bool _usedAiNormalization = false;

  String _selectedTone = 'casual'; // 'casual' or 'formal'
  ContextualTranslationResult? _translationResult;

  DetectedLanguageResult _detectedResult = const DetectedLanguageResult(
    label: 'Waiting for input...',
    code: '-',
    details: 'Type or tap a sample sentence below to detect & normalize.',
  );

  static const Color _primaryPurple = Color(0xFF6D28D9);
  static const Color _accentPurple = Color(0xFF7C3AED);
  static const Color _softLavender = Color(0xFFF3E8FF);
  static const Color _lightSurface = Color(0xFFFAF8FF);

  static const Set<String> _malayAndManglishWords = {
    'saya', 'aku', 'awak', 'kau', 'hang', 'kita', 'kami', 'mereka', 'dia',
    'ini', 'itu', 'dan', 'atau', 'tapi', 'tetapi', 'tp', 'kerana', 'sbb',
    'sebab', 'tidak', 'tak', 'tk', 'x', 'bukan', 'nak', 'nk', 'hendak', 'mau',
    'boleh', 'bleh', 'leh', 'xleh', 'apa', 'apasal', 'mana', 'mn', 'bila',
    'kenapa', 'nape', 'macam', 'mcm', 'bagaimana', 'makan', 'mkn', 'minum',
    'pergi', 'gi', 'pi', 'balik', 'blk', 'rumah', 'umh', 'kerja', 'keje',
    'sangat', 'sgt', 'sudah', 'dah', 'belum', 'blm', 'lah', 'la', 'lor', 'lo',
    'meh', 'kan', 'je', 'jerr', 'pun', 'ada', 'xda', 'xde', 'takde', 'tiada',
    'betul', 'btl', 'salah', 'tau', 'tahu', 'faham', 'phm', 'dekat', 'dkt',
    'sekarang', 'skrg', 'hari', 'hrini', 'datang', 'dtg',
  };

  static const Set<String> _englishWords = {
    'i', 'im', 'me', 'my', 'mine', 'you', 'your', 'he', 'him', 'his', 'she',
    'her', 'we', 'us', 'our', 'they', 'them', 'their', 'it', 'its', 'this',
    'that', 'is', 'am', 'are', 'was', 'were', 'be', 'been', 'have', 'has', 'had',
    'do', 'does', 'did', 'will', 'would', 'can', 'could', 'should', 'want',
    'go', 'going', 'went', 'eat', 'eating', 'drink', 'come', 'get', 'make',
    'the', 'a', 'an', 'to', 'for', 'in', 'on', 'at', 'with', 'from', 'and', 'or',
    'but', 'not', 'so', 'very', 'now', 'later', 'today', 'tomorrow', 'what', 'where',
    'when', 'why', 'how', 'please', 'thanks', 'thank', 'ok', 'okay',
    'sure', 'confirm', 'free', 'busy', 'call', 'msg', 'message', 'text',
    'check', 'send', 'reply', 'meet', 'lunch', 'dinner', 'break', 'class',
    'lecture', 'lab', 'assignment', 'submit', 'late', 'early', 'ready',
    'done', 'cancel', 'change', 'try', 'help', 'sorry', 'tq', 'one', 'way',
  };

  static const Set<String> _pinyinWords = {
    'ni', 'hao', 'wo', 'shi', 'de', 'le', 'ma', 'bu', 'hen', 'zai', 'you',
    'he', 'ren', 'yao', 'chi', 'fan', 'qu', 'lai', 'kan', 'ting', 'shuo',
    'xie', 'xiang', 'yang', 'wei', 'bei', 'shang', 'shenme', 'zenme', 'keyi',
    'mei', 'meiyou', 'dajia', 'pengyou', 'laoshi', 'tongxue', 'mingtian', 'jintian',
  };

  static const List<String> _demoSamples = [
    'saya xleh dtg hrini tp dkt skrg',
    '今天xleh去, tp esok boleh',
    '没关系 lah, semua boleh settle one.',
    'saya tak sure',
    'wo yao chi fan',
  ];

  DetectedLanguageResult _analyzeLanguage(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return const DetectedLanguageResult(
        label: 'Waiting for input...',
        code: '-',
        details: 'Type or tap a sample sentence below to detect & normalize.',
      );
    }

    final hasChineseChars = RegExp(r'[\u4e00-\u9fff]').hasMatch(trimmed);
    final hasPinyinTones = RegExp(
      r'[āáǎàēéěèīíǐìōóǒòūúǔǖǘǚǜ]',
      caseSensitive: false,
    ).hasMatch(trimmed);

    final tokens = RegExp(r'[a-zA-Z]+')
        .allMatches(trimmed.toLowerCase())
        .map((m) => m.group(0)!)
        .toList();

    final malayCount =
        tokens.where((w) => _malayAndManglishWords.contains(w)).length;
    final englishCount = tokens.where((w) => _englishWords.contains(w)).length;
    final pinyinCount = tokens.where((w) => _pinyinWords.contains(w)).length;

    if (hasChineseChars) {
      if (malayCount > 0 || englishCount > 0) {
        return const DetectedLanguageResult(
          label: 'Mixed: Mandarin (Characters) + Malay/English',
          code: 'zh+mixed',
          details: 'Contains Han characters combined with Malay/English text.',
        );
      }
      return const DetectedLanguageResult(
        label: 'Mandarin (Chinese Characters)',
        code: 'zh',
        details: 'Detected Han/CJK script.',
      );
    }

    if (hasPinyinTones || (pinyinCount >= 2 && malayCount == 0)) {
      return DetectedLanguageResult(
        label: 'Mandarin (Romanized / Pinyin)',
        code: 'zh-Latn',
        details: hasPinyinTones
            ? 'Detected Pinyin tone marks.'
            : 'Matched romanized Mandarin syllables ($pinyinCount hits).',
      );
    }

    if (malayCount > 0 && englishCount > 0) {
      return DetectedLanguageResult(
        label: 'Mixed: Malay + English',
        code: 'ms+en',
        details: 'Malay/chat tokens: $malayCount • English tokens: $englishCount',
      );
    }

    if (malayCount > 0) {
      return DetectedLanguageResult(
        label: 'Malay',
        code: 'ms',
        details: 'Matched Malay/chat tokens: $malayCount',
      );
    }

    return const DetectedLanguageResult(
      label: 'English',
      code: 'en',
      details: 'Detected English / Latin script input.',
    );
  }

  void _onInputChanged(String text) {
    _debounce?.cancel();
    final trimmed = text.trim();

    if (trimmed.isEmpty) {
      setState(() {
        _normalizedText = '';
        _replacementBadges = [];
        _isNormalizing = false;
        _usedAiNormalization = false;
        _detectedResult = const DetectedLanguageResult(
          label: 'Waiting for input...',
          code: '-',
          details: 'Type or tap a sample sentence below to detect & normalize.',
        );
        _translationResult = null;
      });
      return;
    }

    setState(() => _isNormalizing = true);

    _debounce = Timer(const Duration(milliseconds: 600), () async {
      try {
        final normResult =
            await AbbreviationNormalizer.normalizeWithAi(trimmed);
        if (!mounted || _textController.text.trim() != trimmed) return;

        final badges = normResult.replacements.entries
            .map((e) => '${e.key} → ${e.value}')
            .toList();

        final langResult = _analyzeLanguage(
          normResult.normalizedText.isNotEmpty
              ? normResult.normalizedText
              : trimmed,
        );

        final translation = normResult.normalizedText.isEmpty
            ? null
            : ContextualTranslator.translate(
                normalizedText: normResult.normalizedText,
                targetLanguageCode: _languageConfig.selectedLanguageCode,
                contextTone: _selectedTone,
              );

        setState(() {
          _normalizedText = normResult.normalizedText;
          _replacementBadges = badges;
          _usedAiNormalization = normResult.usedAi;
          _isNormalizing = false;
          _detectedResult = langResult;
          _translationResult = translation;
        });
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _isNormalizing = false;
          _usedAiNormalization = false;
          _replacementBadges = [];
          _normalizedText = 'AI normalization failed: $e';
        });
      }
    });
  }

  void _applySample(String sample) {
    _textController.text = sample;
    _onInputChanged(sample);
  }

  void _clearInput() {
    _textController.clear();
    _onInputChanged('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String statusBadgeText = _isNormalizing
        ? 'AI thinking...'
        : '${_usedAiNormalization ? 'AI • ' : ''}${_replacementBadges.length} expanded';

    return Scaffold(
      backgroundColor: _lightSurface,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
            decoration: const BoxDecoration(
              color: Color(0xFFEDE9FE),
              border: Border(
                bottom: BorderSide(color: Color(0xFFDDD6FE), width: 1.5),
              ),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.translate_rounded, color: _primaryPurple, size: 26),
                SizedBox(width: 10),
                Flexible(
                  child: Text(
                    'LokalTranslate',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Color(0xFF3B0764),
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 740),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Card(
                        elevation: 2,
                        shadowColor: _primaryPurple.withOpacity(0.10),
                        color: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                          side: const BorderSide(color: Color(0xFFE9D5FF)),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: _softLavender,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Icon(
                                      Icons.auto_awesome,
                                      color: _primaryPurple,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  const Expanded(
                                    child: Text(
                                      'Input Sentence & Chat Normalization',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF1F2937),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              TextField(
                                controller: _textController,
                                onChanged: _onInputChanged,
                                maxLines: 2,
                                minLines: 1,
                                decoration: InputDecoration(
                                  filled: true,
                                  fillColor: Colors.white,
                                  hintText:
                                      'Type chat shorthand like "今天xleh去, tp esok boleh"...',
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(
                                      color: Color(0xFFD8B4FE),
                                    ),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(
                                      color: _primaryPurple,
                                      width: 2,
                                    ),
                                  ),
                                  suffixIcon: _textController.text.isNotEmpty
                                      ? IconButton(
                                          icon: const Icon(
                                            Icons.clear,
                                            color: _primaryPurple,
                                          ),
                                          tooltip: 'Clear text',
                                          onPressed: _clearInput,
                                        )
                                      : null,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: List.generate(_demoSamples.length, (i) {
                                  return ActionChip(
                                    label: Text(
                                      _demoSamples[i],
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        color: Color(0xFF4C1D95),
                                      ),
                                    ),
                                    backgroundColor: _softLavender,
                                    side: const BorderSide(
                                      color: Color(0xFFDDD6FE),
                                    ),
                                    onPressed: () =>
                                        _applySample(_demoSamples[i]),
                                  );
                                }),
                              ),
                              const SizedBox(height: 16),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: _lightSurface,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: const Color(0xFFD8B4FE),
                                    width: 1.5,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        const Flexible(
                                          child: Text(
                                            'NORMALIZED TEXT',
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              letterSpacing: 0.8,
                                              fontWeight: FontWeight.bold,
                                              color: _primaryPurple,
                                            ),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: _primaryPurple,
                                            borderRadius:
                                                BorderRadius.circular(20),
                                          ),
                                          child: Text(
                                            statusBadgeText,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      _normalizedText.isEmpty
                                          ? 'Waiting for chat input...'
                                          : _normalizedText,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF1F2937),
                                      ),
                                    ),
                                    if (_replacementBadges.isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children: _replacementBadges
                                            .map(
                                              (badge) => Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 3,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: Colors.white,
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                  border: Border.all(
                                                    color: const Color(
                                                      0xFFC084FC,
                                                    ),
                                                  ),
                                                ),
                                                child: Text(
                                                  badge,
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    color: _primaryPurple,
                                                  ),
                                                ),
                                              ),
                                            )
                                            .toList(),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: _softLavender.withOpacity(0.55),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: const Color(0xFFC4B5FD),
                                    width: 1.5,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        const Flexible(
                                          child: Text(
                                            'DETECTED INPUT LANGUAGE',
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              letterSpacing: 0.8,
                                              fontWeight: FontWeight.bold,
                                              color: _accentPurple,
                                            ),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: _accentPurple,
                                            borderRadius:
                                                BorderRadius.circular(20),
                                          ),
                                          child: Text(
                                            _detectedResult.code,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      _detectedResult.label,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF1F2937),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _detectedResult.details,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: Colors.grey.shade700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Card(
                        elevation: 2,
                        shadowColor: _primaryPurple.withOpacity(0.10),
                        color: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                          side: const BorderSide(color: Color(0xFFE9D5FF)),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: _softLavender,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Icon(
                                      Icons.psychology_alt_rounded,
                                      color: _primaryPurple,
                                      size: 22,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  const Expanded(
                                    child: Text(
                                      'Contextual Translation',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF1F2937),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              LanguageSelectorWidget(
                                config: _languageConfig,
                                onLanguageChanged: (_) {
                                  _onInputChanged(_textController.text);
                                },
                              ),
                              const SizedBox(height: 14),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  const Text(
                                    'Tone:',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF3B0764),
                                    ),
                                  ),
                                  ChoiceChip(
                                    label: const Text('Casual'),
                                    selected: _selectedTone == 'casual',
                                    selectedColor: const Color(0xFFDDD6FE),
                                    backgroundColor: Colors.white,
                                    side: const BorderSide(
                                      color: Color(0xFFC4B5FD),
                                    ),
                                    onSelected: (selected) {
                                      if (selected) {
                                        setState(() => _selectedTone = 'casual');
                                        _onInputChanged(_textController.text);
                                      }
                                    },
                                  ),
                                  ChoiceChip(
                                    label: const Text('Formal'),
                                    selected: _selectedTone == 'formal',
                                    selectedColor: const Color(0xFFDDD6FE),
                                    backgroundColor: Colors.white,
                                    side: const BorderSide(
                                      color: Color(0xFFC4B5FD),
                                    ),
                                    onSelected: (selected) {
                                      if (selected) {
                                        setState(() => _selectedTone = 'formal');
                                        _onInputChanged(_textController.text);
                                      }
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: _softLavender.withOpacity(0.6),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: const Color(0xFFC4B5FD),
                                    width: 1.5,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Flexible(
                                          child: Text(
                                            'LOKALTRANSLATE SAYS... (${_languageConfig.selectedLanguageName.toUpperCase()})',
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 11,
                                              letterSpacing: 0.8,
                                              fontWeight: FontWeight.bold,
                                              color: _primaryPurple,
                                            ),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: _primaryPurple,
                                            borderRadius:
                                                BorderRadius.circular(20),
                                          ),
                                          child: Text(
                                            _selectedTone.toUpperCase(),
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      _translationResult?.translatedText ??
                                          'Translation will appear here...',
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF1F2937),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}