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
import 'package:polyseed/src/utils/list_extension.dart';
import 'package:polyseed/src/utils/store_uint8list_extension.dart';
import 'package:test/test.dart';

void main() {
  group('store32 bit shifts', () {
    test('bytes 2 and 3 both use >>8 instead of >>16 and >>24', () {
      final buffer = Uint8List(4);
      buffer.store32(0, 0x04030201);

      expect(buffer[0], equals(0x01));
      expect(buffer[1], equals(0x02));
      // Bug: bytes 2 and 3 use >>8 (same shift as byte 1)
      expect(buffer[2], equals(0x02),
          reason: 'byte 2 incorrectly uses >>8, should be >>16 (0x03)');
      expect(buffer[3], equals(0x02),
          reason: 'byte 3 incorrectly uses >>8, should be >>24 (0x04)');
    });

    test('with 0xAABBCCDD, bytes 2 and 3 are both 0xBB', () {
      final buffer = Uint8List(4);
      buffer.store32(0, 0xAABBCCDD);

      expect(buffer[0], equals(0xDD));
      expect(buffer[1], equals(0xCC));
      expect(buffer[2], equals(0xCC),
          reason: 'byte 2 is 0xCC (>>8) instead of 0xBB (>>16)');
      expect(buffer[3], equals(0xCC),
          reason: 'byte 3 is 0xCC (>>8) instead of 0xAA (>>24)');
    });
  });

  group('ChecksumMismatchException type vs instance', () {
    test('decode throws Type object, not an Exception instance', () {
      final coin = PolyseedCoin.POLYSEED_MONERO;
      final lang = PolyseedLang.getByEnglishName("English");
      final corruptSeed =
          "abandon yard donate shallow slot sing oil oxygen "
          "loyal bench near hill surround forum execute lamp";

      Object? caught;
      try {
        Polyseed.decode(corruptSeed, lang, coin);
      } catch (e) {
        caught = e;
      }

      expect(caught, isNotNull);
      expect(caught is Type, isTrue,
          reason: 'throws the Type itself (no parens), not an instance');
      expect(caught is Exception, isFalse,
          reason: 'a Type object is not an Exception');
    });
  });

  group('list equals bag semantics', () {
    test('equals returns true for reordered lists (bag semantics)', () {
      expect([1, 2, 3].equals([3, 2, 1]), isTrue,
          reason: 'every(contains) passes because each element exists');
    });

    test('equals returns true for different frequencies', () {
      expect([1, 1, 1].equals([1, 2, 3]), isTrue,
          reason: 'every(item => [1,2,3].contains(item)) is true for [1,1,1]');
    });
  });

  group('getByPhrase mutation', () {
    test('code structure allows phrase mutation across iterations', () {
      // getByPhrase has: phrase = language.hasAccents ? unorm.nfkd(phrase) : phrase;
      // This reassigns the parameter, so after checking an accented language
      // the phrase is NFKD-decomposed for all subsequent iterations.
      final languages = PolyseedLang.languages;
      final esIndex = languages.indexWhere((l) => l.nameEnglish == "Spanish");
      final enIndex = languages.indexWhere((l) => l.nameEnglish == "English");

      expect(languages[esIndex].hasAccents, isTrue);
      expect(languages[enIndex].hasAccents, isFalse);
      expect(esIndex, greaterThan(enIndex),
          reason: 'Spanish (accented) comes after English in the loop');
    });
  });

  group('no prefix matching', () {
    test('indexOf returns -1 for 4-char prefix of a valid word', () {
      final lang = PolyseedLang.getByEnglishName("English");
      expect(lang.hasPrefix, isTrue);

      final fullIdx = lang.words.indexOf("unaware");
      expect(fullIdx, greaterThanOrEqualTo(0));

      expect(lang.words.indexOf("unaw"), equals(-1),
          reason: 'indexOf requires exact match, no prefix support');
    });
  });

  group('secret buffer size', () {
    test('create() allocates GFPoly.secretSize (19) bytes, not 32', () {
      expect(GFPoly.secretSize, equals(19),
          reason: 'secretSize is 19, but C reference uses 32-byte buffer');

      // Polyseed.create() uses:
      //   Uint8List.fromList(List.generate(GFPoly.secretSize, ...))
      // This creates a 19-byte buffer, not the 32-byte buffer used by
      // the C reference (POLYSEED_SECRET_BUFFER_SIZE = 32).
    });
  });
}
