class AbbreviationNormalizer {
  static final Map<String, String> slangMap = {
    'xleh': 'tidak boleh',
    'xda': 'tiada',
    'hrini': 'hari ini',
    'tp': 'tetapi',
    'dkt': 'dekat',
    'skrg': 'sekarang',
    'dtg': 'datang',
    'nak': 'hendak',
    'tak': 'tidak',
    'sbb': 'sebab',
    'mkn': 'makan',
  };

  static String normalizeText(String input) {
    return input.replaceAllMapped(RegExp(r'[a-zA-Z]+'), (match) {
      String rawWord = match.group(0)!;
      String cleanWord = rawWord.toLowerCase();
      return slangMap[cleanWord] ?? rawWord;
    });
  }
}