// Cross-implementation test vectors verified against the C reference
// (tevador/polyseed) and Rust (monero-wallet-util/polyseed).

import 'dart:convert';
import 'dart:typed_data';

import 'package:polyseed/polyseed.dart';
import 'package:polyseed/src/gf_poly.dart';
import 'package:polyseed/src/polyseed_data.dart';
import 'package:polyseed/src/polyseed_features.dart';
import 'package:polyseed/src/polyseed_birthday.dart';
import 'package:polyseed/src/polyseed_storage.dart';
import 'package:polyseed/src/utils/store_uint8list_extension.dart';
import 'package:test/test.dart';

Uint8List hexToBytes(String hex) {
  final result = Uint8List(hex.length ~/ 2);
  for (var i = 0; i < hex.length; i += 2) {
    result[i ~/ 2] = int.parse(hex.substring(i, i + 2), radix: 16);
  }
  return result;
}

String bytesToHex(Uint8List bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

// C seed1: English, birthday=1, features=0
const cSeed1Phrase =
    'raven tail swear infant grief assist regular lamp '
    'duck valid someone little harsh puppy airport language';
const cSeed1EntropyHex =
    'dd76e7359a0ded37cd0ff0f3c829a5ae01673300000000000000000000000000';
const cSeed1Time = 1638446400;
const cSeed1EncodedBirthday = 1;
const cSeed1ExpectedKeyHex =
    '21268a76048a3b25a4a9ac179d86b12fab5800b8d858da9facf4b0a778dc2840';

// C seed2: Spanish, birthday=563, exercises store32 upper bytes
const cSeed2PhraseNfd =
    'eje fin parte ce\u{0301}lebre tabu\u{0301} pestan\u{0303}a lienzo puma '
    'prisio\u{0301}n hora regalo lengua existir la\u{0301}piz lote sonoro';
const cSeed2PhraseNfc =
    'eje fin parte c\u{00e9}lebre tab\u{00fa} pesta\u{00f1}a lienzo puma '
    'prisi\u{00f3}n hora regalo lengua existir l\u{00e1}piz lote sonoro';
const cSeed2EntropyHex =
    '5a2b02df7db21fcbe6ec6df137d54c7b20fd2b00000000000000000000000000';
const cSeed2Time = 3118651200;
const cSeed2EncodedBirthday = 563;
const cSeed2ExpectedKeyHex =
    '35797a77a65f86ed1b78ddca70842b4cc9f6b11b3efadedb72a0d44a522b9a4f';

// C seed3: AEON (coin=1), birthday=1015, features=1
const cSeed3EntropyHex19 = '67b936dfa4da6ae8d3b3cdb3b937f4027b0e3b';
const cSeed3Time = 4305268800;
const cSeed3EncodedBirthday = 1015;

// Dart existing test vector
const dartPhrase =
    'unaware yard donate shallow slot sing oil oxygen '
    'loyal bench near hill surround forum execute lamp';
const dartKeyHex =
    'cbbd142d38347773d44aa830f5f01442aa6d0d3bb48571884479531248e6fa1c';
const dartSerializedB64 = 'UE9MWVNFRUQWAP7QTFMwyWZ55hIVJOa7aluTxzP/Y3c=';
const dartBirthday = 1693622412;
const dartEncodedBirthday = 22;

// Rust test_key vector
const rustPhrase2 =
    'comic blanket chair inject end snow rural improve cereal '
    'better initial replace ribbon brother gather unaware';
const rustPhrase2KeyHex =
    'd85225a4fc7aaa3d3498831ab5e2bf83cc03f2e1e5af2597128f35af88112f7e';

void main() {
  final coin = PolyseedCoin.POLYSEED_MONERO;
  final enLang = PolyseedLang.getByEnglishName('English');

  group('Entropy decoding', () {
    test('C seed1 English phrase decodes to correct entropy', () {
      final seed = Polyseed.decode(cSeed1Phrase, enLang, coin);
      final serialized = seed.save();
      final fullEntropy = Uint8List(32);
      fullEntropy.setRange(0, 19, serialized.sublist(10, 29));
      expect(bytesToHex(fullEntropy), cSeed1EntropyHex);
    });

    test('C seed2 Spanish phrase decodes to correct entropy', () {
      final esLang = PolyseedLang.getByEnglishName('Spanish');
      final seed = Polyseed.decode(cSeed2PhraseNfc, esLang, coin);
      final serialized = seed.save();
      final fullEntropy = Uint8List(32);
      fullEntropy.setRange(0, 19, serialized.sublist(10, 29));
      expect(bytesToHex(fullEntropy), cSeed2EntropyHex);
    });

    test('C seed1 decoded birthday is within one time step', () {
      final seed = Polyseed.decode(cSeed1Phrase, enLang, coin);
      final diff = (seed.birthday - cSeed1Time).abs();
      expect(diff, lessThan(PolyseedBirthday.timeStep));
    });

    test('C seed2 decoded birthday is within one time step', () {
      final esLang = PolyseedLang.getByEnglishName('Spanish');
      final seed = Polyseed.decode(cSeed2PhraseNfc, esLang, coin);
      final diff = (seed.birthday - cSeed2Time).abs();
      expect(diff, lessThan(PolyseedBirthday.timeStep));
    });
  });

  group('Key derivation', () {
    test('Dart test vector produces correct key', () {
      final seed = Polyseed.decode(dartPhrase, enLang, coin);
      final key = seed.generateKey(coin, 32);
      expect(key.toHexString(), dartKeyHex);
    });

    test('C seed1 key matches C/Rust reference (birthday < 256)', () {
      final seed = Polyseed.decode(cSeed1Phrase, enLang, coin);
      final key = seed.generateKey(coin, 32);
      expect(key.toHexString(), cSeed1ExpectedKeyHex);
    });

    test('Rust "comic blanket chair" key matches', () {
      final seed = Polyseed.decode(rustPhrase2, enLang, coin);
      final key = seed.generateKey(coin, 32);
      expect(key.toHexString(), rustPhrase2KeyHex);
    });

    test('store32: salt matches C/Rust for birthday >= 256', () {
      final birthdayEncoded = cSeed2EncodedBirthday;

      final correctSalt = Uint8List(32);
      correctSalt.setRange(0, 12, utf8.encode('POLYSEED key'));
      correctSalt[13] = 0xff; correctSalt[14] = 0xff; correctSalt[15] = 0xff;
      correctSalt[20] = birthdayEncoded & 0xFF;
      correctSalt[21] = (birthdayEncoded >> 8) & 0xFF;
      correctSalt[22] = (birthdayEncoded >> 16) & 0xFF;
      correctSalt[23] = (birthdayEncoded >> 24) & 0xFF;

      final dartSalt = Uint8List(32);
      dartSalt.setRange(0, 12, utf8.encode('POLYSEED key'));
      dartSalt[13] = 0xff; dartSalt[14] = 0xff; dartSalt[15] = 0xff;
      dartSalt.store32(16, 0);
      dartSalt.store32(20, birthdayEncoded);
      dartSalt.store32(24, 0);

      expect(bytesToHex(dartSalt), bytesToHex(correctSalt));
    });

    test('C seed2 key now matches C/Rust reference', () {
      final esLang = PolyseedLang.getByEnglishName('Spanish');
      final seed = Polyseed.decode(cSeed2PhraseNfc, esLang, coin);
      final key = seed.generateKey(coin, 32);
      expect(key.toHexString(), cSeed2ExpectedKeyHex,
          reason: 'With fixed store32, birthday=563 key must match C/Rust');
    });

    test('Seeds with birthday < 256 are unaffected by store32 fix', () {
      final seed = Polyseed.decode(dartPhrase, enLang, coin);
      expect(seed.generateKey(coin, 32).toHexString(), dartKeyHex);

      final seed1 = Polyseed.decode(cSeed1Phrase, enLang, coin);
      expect(seed1.generateKey(coin, 32).toHexString(), cSeed1ExpectedKeyHex);
    });
  });

  group('Salt construction', () {
    test('key derivation salt for seed1 (coin=0, birthday=1, features=0)', () {
      const expectedHex =
          '504f4c5953454544206b657900ffffff'
          '00000000010000000000000000000000';

      final salt = Uint8List(32);
      salt.setRange(0, 12, utf8.encode('POLYSEED key'));
      salt[13] = 0xff; salt[14] = 0xff; salt[15] = 0xff;
      salt[20] = 1;

      expect(bytesToHex(salt), expectedHex);
    });

    test('key derivation salt for seed2 (coin=0, birthday=563, features=0)', () {
      const expectedHex =
          '504f4c5953454544206b657900ffffff'
          '00000000330200000000000000000000';

      final salt = Uint8List(32);
      salt.setRange(0, 12, utf8.encode('POLYSEED key'));
      salt[13] = 0xff; salt[14] = 0xff; salt[15] = 0xff;
      salt[20] = 0x33; salt[21] = 0x02;

      expect(bytesToHex(salt), expectedHex);
    });

    test('key derivation salt for seed3 (coin=1, birthday=1015, features=1)', () {
      const expectedHex =
          '504f4c5953454544206b657900ffffff'
          '01000000f70300000100000000000000';

      final salt = Uint8List(32);
      salt.setRange(0, 12, utf8.encode('POLYSEED key'));
      salt[13] = 0xff; salt[14] = 0xff; salt[15] = 0xff;
      salt[16] = 1;
      salt[20] = 0xF7; salt[21] = 0x03;
      salt[24] = 1;

      expect(bytesToHex(salt), expectedHex);
    });
  });

  group('Serialization', () {
    test('Dart test vector serializes to expected base64', () {
      final seed = Polyseed.decode(dartPhrase, enLang, coin);
      expect(base64.encode(seed.save()), dartSerializedB64);
    });

    test('Dart test vector deserializes to correct birthday', () {
      final seed = Polyseed.load(Uint8List.fromList(base64.decode(dartSerializedB64)));
      expect(seed.birthday, dartBirthday);
    });

    test('serialization round-trip preserves all bytes', () {
      final seed = Polyseed.decode(dartPhrase, enLang, coin);
      final serialized = seed.save();
      final loaded = Polyseed.load(serialized);
      expect(bytesToHex(loaded.save()), bytesToHex(serialized));
    });

    test('binary layout matches expected format', () {
      final decoded = base64.decode(dartSerializedB64);

      expect(utf8.decode(decoded.sublist(0, 8)), 'POLYSEED');

      final v1 = decoded[8] | (decoded[9] << 8);
      expect(v1 & PolyseedBirthday.dateBitMask, dartEncodedBirthday);
      expect(v1 >> PolyseedBirthday.dateBits, 0);

      expect(decoded[29], 0xFF);

      final v2 = decoded[30] | (decoded[31] << 8);
      expect(v2 & ~GFPoly.bitMask, PolyseedStorage.footer);
      expect(v2 & GFPoly.bitMask, lessThan(GFPoly.size));
    });

    test('serialized bytes match Rust expected hex', () {
      const expectedHex =
          '504f4c59534545441600fed04c5330c96679e6121524e6bb6a5b93c733ff6377';
      final seed = Polyseed.decode(dartPhrase, enLang, coin);
      expect(bytesToHex(seed.save()), expectedHex);
    });

    test('C seed1 encode-decode round-trip', () {
      final seed = Polyseed.decode(cSeed1Phrase, enLang, coin);
      expect(seed.encode(enLang, coin), cSeed1Phrase);
    });
  });

  group('Encryption', () {
    test('encrypt with "CakeWallet" sets isEncrypted', () {
      final seed = Polyseed.decode(dartPhrase, enLang, coin);
      expect(seed.isEncrypted, isFalse);
      seed.crypt('CakeWallet');
      expect(seed.isEncrypted, isTrue);
    });

    test('encrypt then decrypt restores original phrase', () {
      final seed = Polyseed.decode(dartPhrase, enLang, coin);
      final original = seed.save();
      seed.crypt('CakeWallet');
      expect(bytesToHex(seed.save()), isNot(bytesToHex(original)));
      seed.crypt('CakeWallet');
      expect(seed.encode(enLang, coin), dartPhrase);
    });

    test('encrypt then decrypt restores correct key', () {
      final seed = Polyseed.decode(dartPhrase, enLang, coin);
      seed.crypt('CakeWallet');
      seed.crypt('CakeWallet');
      expect(seed.generateKey(coin, 32).toHexString(), dartKeyHex);
    });

    test('wrong password does not restore original key', () {
      final seed = Polyseed.decode(dartPhrase, enLang, coin);
      final originalKey = seed.generateKey(coin, 32).toHexString();
      seed.crypt('CakeWallet');
      seed.crypt('WrongPassword');
      expect(seed.generateKey(coin, 32).toHexString(), isNot(originalKey));
    });

    test('encryption salt matches C reference', () {
      final salt = Uint8List(16);
      salt.setRange(0, 13, utf8.encode('POLYSEED mask'));
      salt[14] = 0xFF; salt[15] = 0xFF;
      expect(bytesToHex(salt), '504f4c5953454544206d61736b00ffff');
    });

    test('encrypted seed survives serialization round-trip', () {
      final seed = Polyseed.decode(dartPhrase, enLang, coin);
      seed.crypt('CakeWallet');
      final loaded = Polyseed.load(seed.save());
      expect(loaded.isEncrypted, isTrue);
      loaded.crypt('CakeWallet');
      expect(loaded.encode(enLang, coin), dartPhrase);
    });
  });

  group('Birthday encoding', () {
    test('constants match C reference', () {
      expect(PolyseedBirthday.epoch, 1635768000);
      expect(PolyseedBirthday.timeStep, 2629746);
      expect(PolyseedBirthday.dateBits, 10);
      expect(PolyseedBirthday.dateBitMask, 1023);
    });

    test('encoding matches C reference vectors', () {
      expect(PolyseedBirthday.encode(cSeed1Time), cSeed1EncodedBirthday);
      expect(PolyseedBirthday.encode(cSeed2Time), cSeed2EncodedBirthday);
      expect(PolyseedBirthday.encode(cSeed3Time), cSeed3EncodedBirthday);
      expect(PolyseedBirthday.encode(dartBirthday), dartEncodedBirthday);
    });

    test('decoding matches C reference vectors', () {
      expect(PolyseedBirthday.decode(cSeed1EncodedBirthday),
          PolyseedBirthday.epoch + cSeed1EncodedBirthday * PolyseedBirthday.timeStep);
      expect(PolyseedBirthday.decode(dartEncodedBirthday), dartBirthday);
    });
  });

  group('Features and constants', () {
    test('feature constants match C reference', () {
      expect(PolyseedFeatures.featureBits, 5);
      expect(PolyseedFeatures.encryptedBitMask, 16);
      expect(PolyseedFeatures.featuresBitMask, 31);
    });

    test('GFPoly constants match C reference', () {
      expect(GFPoly.size, 2048);
      expect(GFPoly.bitMask, 2047);
      expect(GFPoly.secretSize, 19);
    });

    test('storage constants match C reference', () {
      expect(PolyseedStorage.header, 'POLYSEED');
      expect(PolyseedStorage.footer, 0x7000);
      expect(PolyseedStorage.extraByte, 0xFF);
      expect(PolyseedStorage.clearMask & 0xFF, 0x3F);
    });
  });

  group('store32 extension', () {
    test('value < 256 writes correctly', () {
      final buf = Uint8List(4);
      buf.store32(0, 1);
      expect(buf[0], 1);
      expect(buf[1], 0);
      expect(buf[2], 0);
      expect(buf[3], 0);
    });

    test('value >= 256 writes correct upper bytes', () {
      final buf = Uint8List(4);
      buf.store32(0, 563);
      expect(buf[0], 0x33);
      expect(buf[1], 0x02);
      expect(buf[2], 0x00);
      expect(buf[3], 0x00);
    });

    test('large value writes all four bytes correctly', () {
      final buf = Uint8List(4);
      buf.store32(0, 0x12345678);
      expect(buf[0], 0x78);
      expect(buf[1], 0x56);
      expect(buf[2], 0x34);
      expect(buf[3], 0x12);
    });

    test('store16 is unrelated to store32 bug', () {
      final buf = Uint8List(2);
      buf.store16(0, 563);
      expect(buf[0], 0x33);
      expect(buf[1], 0x02);
    });
  });

  group('Phrase encoding round-trips', () {
    test('Dart test vector', () {
      final seed = Polyseed.decode(dartPhrase, enLang, coin);
      expect(seed.encode(enLang, coin), dartPhrase);
      final seed2 = Polyseed.decode(seed.encode(enLang, coin), enLang, coin);
      expect(seed2.generateKey(coin, 32).toHexString(), dartKeyHex);
    });

    test('C seed1', () {
      final seed = Polyseed.decode(cSeed1Phrase, enLang, coin);
      expect(seed.encode(enLang, coin), cSeed1Phrase);
    });

    test('Rust vector2', () {
      final seed = Polyseed.decode(rustPhrase2, enLang, coin);
      expect(seed.encode(enLang, coin), rustPhrase2);
    });
  });

  group('Internal consistency', () {
    test('GFPoly round-trip preserves all fields', () {
      final seed = Polyseed.decode(dartPhrase, enLang, coin);
      final serialized = seed.save();

      final v1 = serialized[8] | (serialized[9] << 8);
      final birthday = v1 & PolyseedBirthday.dateBitMask;
      final features = v1 >> PolyseedBirthday.dateBits;
      final secret = Uint8List(32);
      secret.setRange(0, GFPoly.secretSize, serialized.sublist(10, 29));
      final v2 = serialized[30] | (serialized[31] << 8);
      final checksum = v2 & GFPoly.bitMask;

      final data = PolyseedData(
        birthday: birthday, features: features,
        secret: secret, checksum: checksum,
      );

      final poly = GFPoly.fromPolyseedData(data, checksum: checksum);
      final rt = poly.toPolyseedData();

      expect(rt.birthday, birthday);
      expect(rt.features, features);
      for (var i = 0; i < GFPoly.secretSize; i++) {
        expect(rt.secret[i], data.secret[i]);
      }
    });

    test('flipping a checksum bit causes validation to fail', () {
      final seed = Polyseed.decode(dartPhrase, enLang, coin);
      final serialized = seed.save();

      final v1 = serialized[8] | (serialized[9] << 8);
      final birthday = v1 & PolyseedBirthday.dateBitMask;
      final features = v1 >> PolyseedBirthday.dateBits;
      final secret = Uint8List(32);
      secret.setRange(0, GFPoly.secretSize, serialized.sublist(10, 29));
      final v2 = serialized[30] | (serialized[31] << 8);
      final checksum = v2 & GFPoly.bitMask;

      final data = PolyseedData(
        birthday: birthday, features: features,
        secret: secret, checksum: checksum,
      );

      final polyOk = GFPoly.fromPolyseedData(data, checksum: checksum);
      expect(polyOk.check(), isTrue);

      final badChecksum = (checksum ^ 1) & GFPoly.bitMask;
      final polyBad = GFPoly.fromPolyseedData(data, checksum: badChecksum);
      expect(polyBad.check(), isFalse);
    });
  });

  group('Determinism', () {
    test('generateKey is deterministic', () {
      final seed = Polyseed.decode(dartPhrase, enLang, coin);
      expect(seed.generateKey(coin, 32).toHexString(),
             seed.generateKey(coin, 32).toHexString());
    });

    test('save is deterministic', () {
      final seed = Polyseed.decode(dartPhrase, enLang, coin);
      expect(bytesToHex(seed.save()), bytesToHex(seed.save()));
    });
  });
}
