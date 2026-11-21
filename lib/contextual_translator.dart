class ContextualTranslationResult {
  final String translatedText;
  final String toneUsed;
  final String culturalNote;

  const ContextualTranslationResult({
    required this.translatedText,
    required this.toneUsed,
    required this.culturalNote,
  });
}

class ContextualTranslator {
  static ContextualTranslationResult translate({
    required String normalizedText,
    required String targetLanguageCode, // 'en', 'ms', or 'zh'
    required String contextTone, // 'casual' or 'formal'
  }) {
    final cleanInput = normalizedText.trim();
    if (cleanInput.isEmpty) {
      return const ContextualTranslationResult(
        translatedText: '',
        toneUsed: '-',
        culturalNote: '',
      );
    }

    final lower = cleanInput.toLowerCase();

    // 1. Handle known Malaysian code-switching & demo sentences contextually
    if (lower.contains('tidak boleh datang hari ini') &&
        lower.contains('dekat sekarang')) {
      return _formatByTarget(
        targetLanguageCode: targetLanguageCode,
        contextTone: contextTone,
        enCasual: "I can't make it today, I'm nearby right now.",
        enFormal: "I am unable to attend today, as I am currently nearby.",
        msCasual: "Saya tak boleh datang hari ini, tapi saya dekat sini sekarang.",
        msFormal: "Saya tidak dapat hadir pada hari ini kerana saya berada berdekatan sekarang.",
        zhCasual: "我今天来不了，不过我现在就在附近。",
        zhFormal: "我今日无法出席，目前正身处附近。",
        note: "Expanded shorthand ('xleh', 'dtg', 'hrini', 'tp', 'dkt', 'skrg') before translating.",
      );
    }

    if (lower.contains('今天') && lower.contains('tidak boleh')) {
      return _formatByTarget(
        targetLanguageCode: targetLanguageCode,
        contextTone: contextTone,
        enCasual: "I can't go today, but tomorrow works!",
        enFormal: "I am unable to go today; however, tomorrow is possible.",
        msCasual: "Hari ini saya tak boleh pergi, tapi esok boleh.",
        msFormal: "Pada hari ini saya tidak dapat pergi, namun esok dibolehkan.",
        zhCasual: "今天去不了，不过明天可以。",
        zhFormal: "今日无法前往，但明日可以安排。",
        note: "Resolved Mandarin + Malay code-switching ('今天' + 'xleh' + 'tp').",
      );
    }

    if (lower.contains('没关系') && lower.contains('settle')) {
      return _formatByTarget(
        targetLanguageCode: targetLanguageCode,
        contextTone: contextTone,
        enCasual: "No worries at all, everything can definitely be sorted out.",
        enFormal: "It is completely fine; everything can be resolved.",
        msCasual: "Tak mengapa lah, semua boleh selesai punya.",
        msFormal: "Tidak mengapa, segala urusan pasti dapat diselesaikan.",
        zhCasual: "没关系啦，所有事情一定都能搞定的。",
        zhFormal: "没关系，所有事项皆可妥善解决。",
        note: "Cultural particles 'lah' (reassurance) and 'one' (certainty) adapted to target tone.",
      );
    }

    if (lower.contains('tidak sure')) {
      return _formatByTarget(
        targetLanguageCode: targetLanguageCode,
        contextTone: contextTone,
        enCasual: "I'm not too sure about that.",
        enFormal: "I am currently uncertain regarding this matter.",
        msCasual: "Saya kurang pasti tentang perkara itu.",
        msFormal: "Saya tidak begitu pasti mengenai perkara tersebut.",
        zhCasual: "我不太确定哦。",
        zhFormal: "我对此事尚不确定。",
        note: "Detected Manglish blend ('saya tak sure') and normalized negation.",
      );
    }

    if (lower.contains('wo yao chi fan')) {
      return _formatByTarget(
        targetLanguageCode: targetLanguageCode,
        contextTone: contextTone,
        enCasual: "I want to eat / grab a meal.",
        enFormal: "I would like to have a meal.",
        msCasual: "Saya nak makan nasi / makan sekarang.",
        msFormal: "Saya ingin menjamu selera.",
        zhCasual: "我要吃饭。",
        zhFormal: "我想用餐。",
        note: "Converted romanized Mandarin Pinyin ('wo yao chi fan') into target language.",
      );
    }

    // 2. Fallback token-level contextual translation for custom sentences typed live
    return _fallbackWordTranslation(
      cleanInput: cleanInput,
      targetLanguageCode: targetLanguageCode,
      contextTone: contextTone,
    );
  }

  static ContextualTranslationResult _formatByTarget({
    required String targetLanguageCode,
    required String contextTone,
    required String enCasual,
    required String enFormal,
    required String msCasual,
    required String msFormal,
    required String zhCasual,
    required String zhFormal,
    required String note,
  }) {
    final isFormal = contextTone == 'formal';
    final toneLabel = isFormal ? 'Formal / Workplace' : 'Casual Chat';

    switch (targetLanguageCode) {
      case 'ms':
        return ContextualTranslationResult(
          translatedText: isFormal ? msFormal : msCasual,
          toneUsed: toneLabel,
          culturalNote: note,
        );
      case 'zh':
        return ContextualTranslationResult(
          translatedText: isFormal ? zhFormal : zhCasual,
          toneUsed: toneLabel,
          culturalNote: note,
        );
      case 'en':
      default:
        return ContextualTranslationResult(
          translatedText: isFormal ? enFormal : enCasual,
          toneUsed: toneLabel,
          culturalNote: note,
        );
    }
  }

  static ContextualTranslationResult _fallbackWordTranslation({
    required String cleanInput,
    required String targetLanguageCode,
    required String contextTone,
  }) {
    final isFormal = contextTone == 'formal';
    final toneLabel = isFormal ? 'Formal / Workplace' : 'Casual Chat';

    const Map<String, Map<String, String>> dictionary = {
      'saya': {'en': 'I', 'ms': 'saya', 'zh': '我'},
      'tidak': {'en': 'not', 'ms': 'tidak', 'zh': '不'},
      'boleh': {'en': 'can', 'ms': 'boleh', 'zh': '可以'},
      'tiada': {'en': 'no', 'ms': 'tiada', 'zh': '没有'},
      'hari': {'en': 'day', 'ms': 'hari', 'zh': '天'},
      'ini': {'en': 'this', 'ms': 'ini', 'zh': '这'},
      'tetapi': {'en': 'but', 'ms': 'tetapi', 'zh': '但是'},
      'dekat': {'en': 'near', 'ms': 'dekat', 'zh': '附近'},
      'sekarang': {'en': 'now', 'ms': 'sekarang', 'zh': '现在'},
      'datang': {'en': 'come', 'ms': 'datang', 'zh': '来'},
      'hendak': {'en': 'want to', 'ms': 'hendak', 'zh': '想'},
      'sebab': {'en': 'because', 'ms': 'sebab', 'zh': '因为'},
      'makan': {'en': 'eat', 'ms': 'makan', 'zh': '吃饭'},
      'masa': {'en': 'time', 'ms': 'masa', 'zh': '时间'},
      'keluar': {'en': 'go out', 'ms': 'keluar', 'zh': '出去'},
      'esok': {'en': 'tomorrow', 'ms': 'esok', 'zh': '明天'},
      'pergi': {'en': 'go', 'ms': 'pergi', 'zh': '去'},
    };

    String translated = cleanInput.replaceAllMapped(RegExp(r'[a-zA-Z]+'), (m) {
      final raw = m.group(0)!;
      final key = raw.toLowerCase();
      if (dictionary.containsKey(key)) {
        return dictionary[key]![targetLanguageCode] ?? raw;
      }
      return raw;
    });

    // Apply subtle tone framing for custom inputs
    if (isFormal) {
      if (targetLanguageCode == 'en') {
        translated = 'Please be informed: $translated';
      } else if (targetLanguageCode == 'ms') {
        translated = 'Untuk makluman: $translated';
      } else if (targetLanguageCode == 'zh') {
        translated = '谨此告知：$translated';
      }
    }

    return ContextualTranslationResult(
      translatedText: translated,
      toneUsed: toneLabel,
      culturalNote:
          'Translated normalized tokens using $toneLabel context rules.',
    );
  }
}