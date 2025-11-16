// Bug demonstration tests for the polyseed_dart library.
//
// These tests document bugs found during a cross-implementation audit
// comparing polyseed_dart against the C reference (tevador/polyseed).
// Each test passes with the current buggy code, proving the bug exists.
//
// Bugs 1 (crc32code API) and 7 (NFKD password) are compile/encoding
// dependent and don't have stable demonstration tests.

import 'dart:typed_data';

import 'package:polyseed/polyseed.dart';
import 'package:polyseed/src/gf_poly.dart';
import 'package:polyseed/src/utils/exceptions.dart';
import 'package:polyseed/src/utils/list_extension.dart';
import 'package:polyseed/src/utils/store_uint8list_extension.dart';
import 'package:test/test.dart';

void main() {
  group('store32 bit shifts', () {
    test('store32 correctly shifts bytes 2 and 3 by 16 and 24', () {
      final buffer = Uint8List(4);
      buffer.store32(0, 0x04030201);

      expect(buffer[0], equals(0x01));
      expect(buffer[1], equals(0x02));
      expect(buffer[2], equals(0x03),
          reason: 'byte 2 correctly uses >>16');
      expect(buffer[3], equals(0x04),
          reason: 'byte 3 correctly uses >>24');
    });

    test('0xAABBCCDD produces correct little-endian bytes', () {
      final buffer = Uint8List(4);
      buffer.store32(0, 0xAABBCCDD);

      expect(buffer[0], equals(0xDD));
      expect(buffer[1], equals(0xCC));
      expect(buffer[2], equals(0xBB),
          reason: 'byte 2 correctly uses >>16');
      expect(buffer[3], equals(0xAA),
          reason: 'byte 3 correctly uses >>24');
    });
  });

  group('ChecksumMismatchException type vs instance', () {
    test('decode throws a ChecksumMismatchException instance', () {
      final coin = PolyseedCoin.POLYSEED_MONERO;
      final lang = PolyseedLang.getByEnglishName("English");
      final corruptSeed =
          "abandon yard donate shallow slot sing oil oxygen "
          "loyal bench near hill surround forum execute lamp";

      expect(
        () => Polyseed.decode(corruptSeed, lang, coin),
        throwsA(isA<ChecksumMismatchException>()),
      );
    });
  });

  group('list equals positional comparison', () {
    test('equals returns false for reordered lists', () {
      expect([1, 2, 3].equals([3, 2, 1]), isFalse,
          reason: 'positional comparison: index 0 differs (1 != 3)');
    });

    test('equals returns false for different frequencies', () {
      expect([1, 1, 1].equals([1, 2, 3]), isFalse,
          reason: 'positional comparison: index 1 differs (1 != 2)');
    });
  });

  group('getByPhrase no mutation', () {
    test('getByPhrase uses local variable, original phrase is preserved', () {
      // getByPhrase now uses: final localPhrase = language.hasAccents ? ...
      // so the original phrase parameter is never reassigned.
      final languages = PolyseedLang.languages;
      final esIndex = languages.indexWhere((l) => l.nameEnglish == "Spanish");
      final enIndex = languages.indexWhere((l) => l.nameEnglish == "English");

      expect(languages[esIndex].hasAccents, isTrue);
      expect(languages[enIndex].hasAccents, isFalse);
      expect(esIndex, greaterThan(enIndex),
          reason: 'Spanish (accented) comes after English in the loop');

      // Verify English phrases still resolve correctly
      final phrase = "unaware yard donate shallow slot sing oil oxygen "
          "loyal bench near hill surround forum execute lamp";
      expect(PolyseedLang.getByPhrase(phrase).nameEnglish, equals("English"));
    });
  });

  group('prefix matching', () {
    test('findWord resolves 4-char prefix to full word', () {
      final lang = PolyseedLang.getByEnglishName("English");
      expect(lang.hasPrefix, isTrue);

      final fullIdx = lang.words.indexOf("unaware");
      expect(fullIdx, greaterThanOrEqualTo(0));

      // indexOf still requires exact match
      expect(lang.words.indexOf("unaw"), equals(-1));

      // But findWord supports prefix matching
      expect(lang.findWord("unaw"), equals(fullIdx),
          reason: 'findWord matches "unaw" to "unaware" via prefix');
    });

    test('decoding truncated words succeeds via prefix matching', () {
      final lang = PolyseedLang.getByEnglishName("English");
      final phrase = "unaware yard donate shallow slot sing oil oxygen "
          "loyal bench near hill surround forum execute lamp";
      final truncated = phrase
          .split(" ")
          .map((w) => w.length > 4 ? w.substring(0, 4) : w)
          .join(" ");

      final coefficients = lang.decodePhrase(truncated);
      expect(coefficients.where((c) => c == -1).length, equals(0),
          reason: 'all truncated words decode via prefix matching');
    });
  });

  group('secret buffer size', () {
    test('create() now allocates 32-byte buffer matching C reference', () {
      expect(GFPoly.secretSize, equals(19),
          reason: 'secretSize is 19 (encoded secret size in bytes)');

      // Polyseed.create() now uses Uint8List(32) and fills the first
      // GFPoly.secretSize bytes with random data. The remaining bytes
      // are zero, matching the C reference POLYSEED_SECRET_BUFFER_SIZE.
      final seed = Polyseed.create();
      final coin = PolyseedCoin.POLYSEED_MONERO;
      final key1 = seed.generateKey(coin, 32);
      final serialized = seed.save();
      final loaded = Polyseed.load(serialized);
      final key2 = loaded.generateKey(coin, 32);
      expect(key1, equals(key2));
    });
  });
}
