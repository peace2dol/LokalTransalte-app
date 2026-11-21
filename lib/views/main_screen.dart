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
  final LanguageConfig _languageConfig = LanguageConfig();
  final TextEditingController _textController = TextEditingController();

  String _normalizedText = '';
  List<String> _replacementBadges = [];
  String _selectedTone = 'casual'; // 'casual' or 'formal'
  ContextualTranslationResult? _translationResult;

  DetectedLanguageResult _detectedResult = const DetectedLanguageResult(
    label: 'Waiting for input...',
    code: '-',
    details: 'Type or tap a sample sentence below to detect & normalize.',
  );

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
    'sekarang', 'skrg', 'hari', 'hrini', 'datang', 'dtg'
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
    'done', 'cancel', 'change', 'try', 'help', 'sorry', 'tq', 'one', 'way'
  };

  static const Set<String> _pinyinWords = {
    'ni', 'hao', 'wo', 'shi', 'de', 'le', 'ma', 'bu', 'hen', 'zai', 'you',
    'he', 'ren', 'yao', 'chi', 'fan', 'qu', 'lai', 'kan', 'ting', 'shuo',
    'xie', 'xiang', 'yang', 'wei', 'bei', 'shang', 'shenme', 'zenme', 'keyi',
    'mei', 'meiyou', 'dajia', 'pengyou', 'laoshi', 'tongxue', 'mingtian', 'jintian'
  };

  static const List<String> _demoSamples = [
    'saya xleh dtg hrini tp dkt skrg',
    '今天xleh去, tp esok boleh',
    '没关系 lah, semua boleh settle one.',
    'saya tak sure',
    'wo yao chi fan',
  ];

  static const List<Color> _chipColors = [
    Color(0xFFE0F2FE),
    Color(0xFFFEF3C7),
    Color(0xFFF3E8FF),
    Color(0xFFDCFCE7),
    Color(0xFFFFE4E6),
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
    final hasPinyinTones =
        RegExp(r'[āáǎàēéěèīíǐìōóǒòūúǔǖǘǚǜ]', caseSensitive: false)
            .hasMatch(trimmed);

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

  Color _accentColorForCode(String code) {
    if (code.startsWith('zh')) return Colors.deepPurple;
    if (code.contains('+')) return Colors.deepOrange;
    if (code == 'ms') return Colors.teal;
    if (code == 'en') return Colors.blue;
    return Colors.indigo;
  }

  void _onInputChanged(String text) {
    final trimmed = text.trim();
    final normalizedOutput =
        trimmed.isEmpty ? '' : AbbreviationNormalizer.normalizeText(trimmed);

    final List<String> changeBadges = [];
    if (trimmed.isNotEmpty) {
      for (final match in RegExp(r'[a-zA-Z]+').allMatches(trimmed)) {
        final rawWord = match.group(0)!;
        final cleanRaw = rawWord.toLowerCase();
        final expanded = AbbreviationNormalizer.slangMap[cleanRaw];
        if (expanded != null && rawWord != expanded) {
          changeBadges.add('$rawWord → $expanded');
        }
      }
    }

    final langResult = _analyzeLanguage(
      normalizedOutput.isNotEmpty ? normalizedOutput : text,
    );

    final translation = normalizedOutput.isEmpty
        ? null
        : ContextualTranslator.translate(
            normalizedText: normalizedOutput,
            targetLanguageCode: _languageConfig.selectedLanguageCode,
            contextTone: _selectedTone,
          );

    setState(() {
      _normalizedText = normalizedOutput;
      _replacementBadges = changeBadges;
      _detectedResult = langResult;
      _translationResult = translation;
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
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = _accentColorForCode(_detectedResult.code);

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFEEF2FF),
              Color(0xFFFDF2F8),
              Color(0xFFECFEFF),
            ],
          ),
        ),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0xFF4F46E5),
                    Color(0xFF7C3AED),
                    Color(0xFF0EA5E9),
                  ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 8,
                    offset: Offset(0, 3),
                  ),
                ],
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.translate_rounded, color: Colors.white, size: 24),
                  SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      'LokalTranslate',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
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
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Card(
                          elevation: 4,
                          shadowColor: Colors.indigo.withOpacity(0.15),
                          color: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                            side: BorderSide(color: Colors.indigo.shade100),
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
                                        color: Colors.amber.shade100,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(
                                        Icons.auto_awesome,
                                        color: Colors.amber.shade800,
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
                                    fillColor: const Color(0xFFF8FAFC),
                                    hintText:
                                        'Type chat shorthand like "今天xleh去, tp esok boleh"...',
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide(color: Colors.indigo.shade200),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(
                                        color: Color(0xFF7C3AED),
                                        width: 2,
                                      ),
                                    ),
                                    suffixIcon: _textController.text.isNotEmpty
                                        ? IconButton(
                                            icon: const Icon(Icons.clear, color: Colors.pink),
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
                                        ),
                                      ),
                                      backgroundColor:
                                          _chipColors[i % _chipColors.length],
                                      side: BorderSide.none,
                                      onPressed: () => _applySample(_demoSamples[i]),
                                    );
                                  }),
                                ),
                                const SizedBox(height: 16),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: Colors.amber.shade50,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: Colors.amber.shade300,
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
                                              'NORMALIZED TEXT',
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11,
                                                letterSpacing: 0.8,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.amber.shade900,
                                              ),
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.amber.shade800,
                                              borderRadius: BorderRadius.circular(20),
                                            ),
                                            child: Text(
                                              '${_replacementBadges.length} expanded',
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
                                        ),
                                      ),
                                      if (_replacementBadges.isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 6,
                                          children: _replacementBadges
                                              .map((badge) => Container(
                                                    padding: const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 3,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: Colors.white,
                                                      borderRadius:
                                                          BorderRadius.circular(8),
                                                      border: Border.all(
                                                        color: Colors.amber.shade300,
                                                      ),
                                                    ),
                                                    child: Text(
                                                      badge,
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        fontWeight: FontWeight.w600,
                                                        color: Colors.amber.shade900,
                                                      ),
                                                    ),
                                                  ))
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
                                    color: accent.withOpacity(0.08),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: accent.withOpacity(0.35),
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
                                              'DETECTED INPUT LANGUAGE',
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11,
                                                letterSpacing: 0.8,
                                                fontWeight: FontWeight.bold,
                                                color: accent,
                                              ),
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: accent,
                                              borderRadius: BorderRadius.circular(20),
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
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        _detectedResult.details,
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: Colors.grey.shade800,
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
                          elevation: 4,
                          shadowColor: Colors.teal.withOpacity(0.18),
                          color: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                            side: BorderSide(color: Colors.teal.shade200),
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
                                        color: Colors.teal.shade100,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(
                                        Icons.psychology_alt_rounded,
                                        color: Colors.teal.shade800,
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
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    const Text(
                                      'Context Tone:',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    ChoiceChip(
                                      label: const Text('Casual Chat'),
                                      selected: _selectedTone == 'casual',
                                      selectedColor: Colors.teal.shade200,
                                      onSelected: (selected) {
                                        if (selected) {
                                          setState(() => _selectedTone = 'casual');
                                          _onInputChanged(_textController.text);
                                        }
                                      },
                                    ),
                                    ChoiceChip(
                                      label: const Text('Formal / Workplace'),
                                      selected: _selectedTone == 'formal',
                                      selectedColor: Colors.indigo.shade200,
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
                                    gradient: LinearGradient(
                                      colors: [
                                        Colors.teal.shade50,
                                        Colors.cyan.shade50,
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: Colors.teal.shade300,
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
                                              'CONTEXTUAL TRANSLATION (${_languageConfig.selectedLanguageName.toUpperCase()})',
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11,
                                                letterSpacing: 0.8,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.teal.shade900,
                                              ),
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.teal.shade700,
                                              borderRadius: BorderRadius.circular(20),
                                            ),
                                            child: Text(
                                              _selectedTone == 'formal'
                                                  ? 'Formal'
                                                  : 'Casual',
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
                                        _translationResult == null ||
                                                _translationResult!
                                                    .translatedText.isEmpty
                                            ? 'Enter or tap a sentence above to generate contextual translation...'
                                            : _translationResult!.translatedText,
                                        style: const TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      if (_translationResult != null &&
                                          _translationResult!
                                              .culturalNote.isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Icon(
                                              Icons.info_outline_rounded,
                                              size: 16,
                                              color: Colors.teal.shade800,
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                _translationResult!.culturalNote,
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  fontStyle: FontStyle.italic,
                                                  color: Colors.teal.shade900,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Card(
                          elevation: 4,
                          shadowColor: Colors.purple.withOpacity(0.15),
                          color: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                            side: BorderSide(color: Colors.purple.shade100),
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
                                        color: Colors.pink.shade100,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(
                                        Icons.tune_rounded,
                                        color: Colors.pink.shade700,
                                        size: 20,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    const Expanded(
                                      child: Text(
                                        'Target Language Settings',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                LanguageSelectorWidget(
                                  config: _languageConfig,
                                  onLanguageChanged: (newCode) {
                                    setState(() {
                                      _languageConfig.setLanguage(newCode);
                                    });
                                    _onInputChanged(_textController.text);
                                  },
                                ),
                                const SizedBox(height: 16),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        Colors.indigo.shade50,
                                        Colors.purple.shade50,
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: Colors.deepPurple.shade200,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'ACTIVE CONFIGURATION STATE',
                                        style: TextStyle(
                                          fontSize: 11,
                                          letterSpacing: 0.8,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.deepPurple.shade700,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        'Language Name: ${_languageConfig.selectedLanguageName}',
                                        style: const TextStyle(fontSize: 15),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Target Language Code: "${_languageConfig.selectedLanguageCode}"',
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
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
      ),
    );
  }
}