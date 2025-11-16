import 'package:polyseed/src/mnemonics/cs_lang.dart';
import 'package:polyseed/src/mnemonics/en_lang.dart';
import 'package:polyseed/src/mnemonics/es_lang.dart';
import 'package:polyseed/src/mnemonics/fr_lang.dart';
import 'package:polyseed/src/mnemonics/it_lang.dart';
import 'package:polyseed/src/mnemonics/jp_lang.dart';
import 'package:polyseed/src/mnemonics/ko_lang.dart';
import 'package:polyseed/src/mnemonics/pt_lang.dart';
import 'package:polyseed/src/mnemonics/zh_s_lang.dart';
import 'package:polyseed/src/mnemonics/zh_t_lang.dart';
import 'package:polyseed/src/utils/exceptions.dart';
import 'package:polyseed/src/utils/list_extension.dart';
import 'package:unorm_dart/unorm_dart.dart' as unorm;

class PolyseedLang {
  /// The native name of the language
  final String name;

  /// The english name of the language
  final String nameEnglish;

  /// The string seperator used to join and separate the phrase
  final String separator;

  final bool isSorted;
  final bool hasPrefix;
  final bool hasAccents;
  final bool compose;

  /// The List of BIP-32 words available in the language
  final List<String> words;

  const PolyseedLang(
      {required this.name,
      required this.nameEnglish,
      required this.separator,
      required this.isSorted,
      required this.hasPrefix,
      required this.hasAccents,
      required this.compose,
      required this.words});

  /// A list of all available [PolyseedLang] instances
  static const languages = [
    csLang,
    enLang,
    esLang,
    frLang,
    itLang,
    jpLang,
    koLang,
    ptLang,
    zhsLang,
    zhtLang
  ];

  /// Get the [PolyseedLang] by it's name eg. "español"
  static PolyseedLang getByName(String name) =>
      languages.firstWhere((e) => e.name.toLowerCase() == name.toLowerCase());

  /// Get the [PolyseedLang] by it's english name eg. "Chinese (Simplified)"
  static PolyseedLang getByEnglishName(String englishName) =>
      languages.firstWhere(
          (e) => e.nameEnglish.toLowerCase() == englishName.toLowerCase());

  /// Get the [PolyseedLang] using the words of [phrase]
  static PolyseedLang getByPhrase(String phrase) {
    PolyseedLang? matched;
    for (var language in languages) {
      final phraseWords =
          language.normalizeSeparator(phrase).split(language.separator);
      if (phraseWords.every((word) => language.findWord(word) >= 0)) {
        if (matched != null) {
          throw AmbiguousLangException();
        }
        matched = language;
      }
    }
    if (matched == null) throw UnknownLangException();
    return matched;
  }

  /// Check if the given words of a [phrase] are from a valid BIP-32 [PolyseedLang]
  static bool isValidPhrase(String phrase) {
    try {
      getByPhrase(phrase);
      return true;
    } on UnknownLangException catch (_) {
      return false;
    }
  }

  /// Find a word in the word list, supporting prefix matching for languages
  /// with hasPrefix=true and accent-stripping for languages with hasAccents=true.
  int findWord(String word) {
    if (hasPrefix) {
      return _prefixMatchSearch(word);
    } else {
      final target = hasAccents ? unorm.nfkd(word) : word;
      final idx = words.indexWhere((w) => (hasAccents ? unorm.nfkd(w) : w) == target);
      return idx;
    }
  }

  int _prefixMatchSearch(String word) {
    const prefixLen = 4;

    String stripAccents(String s) =>
      unorm.nfkd(s).runes.where((r) => String.fromCharCode(r).codeUnitAt(0) < 128).map((r) => String.fromCharCode(r)).join();

    final targetWord = hasAccents ? stripAccents(word) : word;
    final targetChars = targetWord.runes.toList();

    int? matchIdx;
    for (var i = 0; i < words.length; i++) {
      final langWord = hasAccents ? stripAccents(words[i]) : words[i];
      final langChars = langWord.runes.toList();

      var matches = true;
      var count = 0;
      for (var j = 0; j < prefixLen && j < targetChars.length && j < langChars.length; j++) {
        if (targetChars[j] != langChars[j]) {
          matches = false;
          break;
        }
        count++;
      }
      if (count < prefixLen) {
        if (count < targetChars.length || count < langChars.length) {
          matches = false;
        }
      }

      if (matches) {
        if (matchIdx != null) {
          return -1; // ambiguous prefix
        }
        matchIdx = i;
      }
    }
    return matchIdx ?? -1;
  }

  /// Decode a valid seed [phrase] into it's coefficients
  List<int> decodePhrase(String phrase) => normalizeSeparator(phrase)
      .split(separator)
      .map((e) => findWord(e))
      .toList();

  /// Encode a seed [coefficients] into a valid seed phrase
  String encodePhrase(List<int> coefficients) =>
      coefficients.map((e) => words[e]).join(separator);

  /// Replace space with the expected [separator] to improve compatibility
  String normalizeSeparator(String phrase) =>
      separator != '\u0020' ? phrase.replaceAll("\u0020", separator) : phrase;
}
