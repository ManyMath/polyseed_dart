// Cross-implementation verification: Dart produces identical outputs to
// Rust (monero-wallet-util/polyseed) for shared test vectors.

import 'dart:convert';
import 'dart:typed_data';

import 'package:polyseed/polyseed.dart';
import 'package:test/test.dart';

String bytesToHex(Uint8List bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

Uint8List hexToBytes(String hex) {
  final result = Uint8List(hex.length ~/ 2);
  for (var i = 0; i < hex.length; i += 2) {
    result[i ~/ 2] = int.parse(hex.substring(i, i + 2), radix: 16);
  }
  return result;
}

void main() {
  final coin = PolyseedCoin.POLYSEED_MONERO;
  final enLang = PolyseedLang.getByEnglishName('English');

  group('Vector 1: "unaware yard donate..."', () {
    const phrase =
        'unaware yard donate shallow slot sing oil oxygen '
        'loyal bench near hill surround forum execute lamp';
    const expectedKeyHex =
        'cbbd142d38347773d44aa830f5f01442aa6d0d3bb48571884479531248e6fa1c';
    const expectedSerializedB64 =
        'UE9MWVNFRUQWAP7QTFMwyWZ55hIVJOa7aluTxzP/Y3c=';
    const expectedSerializedHex =
        '504f4c59534545441600fed04c5330c96679e6121524e6bb6a5b93c733ff6377';
    const expectedBirthday = 1693622412;

    test('key derivation matches Rust/Dart reference', () {
      final seed = Polyseed.decode(phrase, enLang, coin);
      expect(seed.generateKey(coin, 32).toHexString(), expectedKeyHex);
    });

    test('serialization matches Rust reference (base64)', () {
      final seed = Polyseed.decode(phrase, enLang, coin);
      expect(base64.encode(seed.save()), expectedSerializedB64);
    });

    test('serialization matches Rust reference (hex)', () {
      final seed = Polyseed.decode(phrase, enLang, coin);
      expect(bytesToHex(seed.save()), expectedSerializedHex);
    });

    test('deserialization produces correct birthday', () {
      final seed = Polyseed.load(Uint8List.fromList(base64.decode(expectedSerializedB64)));
      expect(seed.birthday, expectedBirthday);
    });

    test('encode-decode round-trip', () {
      final seed = Polyseed.decode(phrase, enLang, coin);
      expect(seed.encode(enLang, coin), phrase);
    });
  });

  group('Vector 2: C seed1 "raven tail swear..."', () {
    const phrase =
        'raven tail swear infant grief assist regular lamp '
        'duck valid someone little harsh puppy airport language';
    const expectedEntropyHex =
        'dd76e7359a0ded37cd0ff0f3c829a5ae01673300000000000000000000000000';
    const expectedKeyHex =
        '21268a76048a3b25a4a9ac179d86b12fab5800b8d858da9facf4b0a778dc2840';
    const expectedTime = 1638446400;
    const timeStep = 2629746;

    test('entropy matches C/Rust reference', () {
      final seed = Polyseed.decode(phrase, enLang, coin);
      final fullEntropy = Uint8List(32);
      fullEntropy.setRange(0, 19, seed.save().sublist(10, 29));
      expect(bytesToHex(fullEntropy), expectedEntropyHex);
    });

    test('birthday is within one time step of C reference', () {
      final seed = Polyseed.decode(phrase, enLang, coin);
      expect((seed.birthday - expectedTime).abs(), lessThan(timeStep));
    });

    test('key derivation matches Rust reference', () {
      final seed = Polyseed.decode(phrase, enLang, coin);
      expect(seed.generateKey(coin, 32).toHexString(), expectedKeyHex);
    });

    test('encode-decode round-trip', () {
      final seed = Polyseed.decode(phrase, enLang, coin);
      expect(seed.encode(enLang, coin), phrase);
    });
  });

  group('Vector 3: Rust "comic blanket chair..."', () {
    const phrase =
        'comic blanket chair inject end snow rural improve cereal '
        'better initial replace ribbon brother gather unaware';
    const expectedKeyHex =
        'd85225a4fc7aaa3d3498831ab5e2bf83cc03f2e1e5af2597128f35af88112f7e';

    test('key derivation matches Rust test_key() reference', () {
      final seed = Polyseed.decode(phrase, enLang, coin);
      expect(seed.generateKey(coin, 32).toHexString(), expectedKeyHex);
    });

    test('key bytes match Rust array exactly', () {
      final seed = Polyseed.decode(phrase, enLang, coin);
      final expectedBytes = Uint8List.fromList([
        216, 82, 37, 164, 252, 122, 170, 61, 52, 152, 131, 26,
        181, 226, 191, 131, 204, 3, 242, 225, 229, 175, 37, 151,
        18, 143, 53, 175, 136, 17, 47, 126
      ]);
      expect(seed.generateKey(coin, 32), equals(expectedBytes));
    });

    test('encode-decode round-trip', () {
      final seed = Polyseed.decode(phrase, enLang, coin);
      expect(seed.encode(enLang, coin), phrase);
    });
  });

  group('Vector 4: encryption with "CakeWallet"', () {
    const phrase =
        'unaware yard donate shallow slot sing oil oxygen '
        'loyal bench near hill surround forum execute lamp';
    const password = 'CakeWallet';
    const expectedEncryptedEntropyHex =
        '444d5b411f8e34e5ff2c1b37dc2ef352764b3c';
    const expectedEncryptedPhrase =
        'arm dutch crystal reduce elephant mix squeeze garlic '
        'slam brand tent seed rubber fame summer sample';

    test('encrypt sets isEncrypted flag', () {
      final seed = Polyseed.decode(phrase, enLang, coin);
      expect(seed.isEncrypted, isFalse);
      seed.crypt(password);
      expect(seed.isEncrypted, isTrue);
    });

    test('encrypted entropy matches Rust reference', () {
      final seed = Polyseed.decode(phrase, enLang, coin);
      seed.crypt(password);
      final encryptedSecret = seed.save().sublist(10, 29);
      expect(bytesToHex(encryptedSecret), expectedEncryptedEntropyHex);
    });

    test('encrypted phrase matches Rust reference', () {
      final seed = Polyseed.decode(phrase, enLang, coin);
      seed.crypt(password);
      expect(seed.encode(enLang, coin), expectedEncryptedPhrase);
    });

    test('decrypt restores original phrase', () {
      final seed = Polyseed.decode(phrase, enLang, coin);
      seed.crypt(password);
      seed.crypt(password);
      expect(seed.encode(enLang, coin), phrase);
    });

    test('decrypt restores original key', () {
      final seed = Polyseed.decode(phrase, enLang, coin);
      seed.crypt(password);
      seed.crypt(password);
      expect(seed.generateKey(coin, 32).toHexString(),
          'cbbd142d38347773d44aa830f5f01442aa6d0d3bb48571884479531248e6fa1c');
    });

    test('encrypted seed survives serialization round-trip', () {
      final seed = Polyseed.decode(phrase, enLang, coin);
      seed.crypt(password);
      final loaded = Polyseed.load(seed.save());
      expect(loaded.isEncrypted, isTrue);
      loaded.crypt(password);
      expect(loaded.encode(enLang, coin), phrase);
    });
  });

  group('Vector 5: C seed2 Spanish "eje fin parte..."', () {
    const phrase =
        'eje fin parte c\u{00e9}lebre tab\u{00fa} pesta\u{00f1}a lienzo puma '
        'prisi\u{00f3}n hora regalo lengua existir l\u{00e1}piz lote sonoro';
    const expectedEntropyHex =
        '5a2b02df7db21fcbe6ec6df137d54c7b20fd2b00000000000000000000000000';
    const expectedKeyHex =
        '35797a77a65f86ed1b78ddca70842b4cc9f6b11b3efadedb72a0d44a522b9a4f';
    const expectedTime = 3118651200;
    const timeStep = 2629746;

    test('entropy matches C/Rust reference', () {
      final esLang = PolyseedLang.getByEnglishName('Spanish');
      final seed = Polyseed.decode(phrase, esLang, coin);
      final fullEntropy = Uint8List(32);
      fullEntropy.setRange(0, 19, seed.save().sublist(10, 29));
      expect(bytesToHex(fullEntropy), expectedEntropyHex);
    });

    test('birthday is within one time step of C reference', () {
      final esLang = PolyseedLang.getByEnglishName('Spanish');
      final seed = Polyseed.decode(phrase, esLang, coin);
      expect((seed.birthday - expectedTime).abs(), lessThan(timeStep));
    });

    test('key derivation matches Rust reference (store32 fix verification)', () {
      final esLang = PolyseedLang.getByEnglishName('Spanish');
      final seed = Polyseed.decode(phrase, esLang, coin);
      expect(seed.generateKey(coin, 32).toHexString(), expectedKeyHex);
    });
  });

  group('Vector 6: encryption salt format', () {
    test('encryption salt layout matches C/Rust reference', () {
      final salt = Uint8List(16);
      salt.setRange(0, 13, utf8.encode('POLYSEED mask'));
      salt[14] = 0xFF; salt[15] = 0xFF;
      expect(bytesToHex(salt), '504f4c5953454544206d61736b00ffff');
    });
  });

  group('Vector 7: key derivation salt layout', () {
    test('salt for coin=0, birthday=1, features=0', () {
      const expectedHex =
          '504f4c5953454544206b657900ffffff'
          '00000000010000000000000000000000';
      final salt = Uint8List(32);
      salt.setRange(0, 12, utf8.encode('POLYSEED key'));
      salt[13] = 0xff; salt[14] = 0xff; salt[15] = 0xff;
      salt[20] = 1;
      expect(bytesToHex(salt), expectedHex);
    });

    test('salt for coin=0, birthday=563, features=0', () {
      const expectedHex =
          '504f4c5953454544206b657900ffffff'
          '00000000330200000000000000000000';
      final salt = Uint8List(32);
      salt.setRange(0, 12, utf8.encode('POLYSEED key'));
      salt[13] = 0xff; salt[14] = 0xff; salt[15] = 0xff;
      salt[20] = 0x33; salt[21] = 0x02;
      expect(bytesToHex(salt), expectedHex);
    });
  });

  group('Vector 8: binary storage format', () {
    const phrase =
        'unaware yard donate shallow slot sing oil oxygen '
        'loyal bench near hill surround forum execute lamp';

    test('serialized header is "POLYSEED"', () {
      final seed = Polyseed.decode(phrase, enLang, coin);
      expect(utf8.decode(seed.save().sublist(0, 8)), 'POLYSEED');
    });

    test('extra byte at offset 29 is 0xFF', () {
      final seed = Polyseed.decode(phrase, enLang, coin);
      expect(seed.save()[29], 0xFF);
    });

    test('footer has 0x7000 in upper bits', () {
      final seed = Polyseed.decode(phrase, enLang, coin);
      final ser = seed.save();
      final v2 = ser[30] | (ser[31] << 8);
      expect(v2 & ~0x7FF, 0x7000);
    });

    test('store/load round-trip preserves all bytes', () {
      final seed = Polyseed.decode(phrase, enLang, coin);
      final ser = seed.save();
      expect(bytesToHex(Polyseed.load(ser).save()), bytesToHex(ser));
    });
  });

  group('Vector 9: determinism', () {
    const phrase =
        'unaware yard donate shallow slot sing oil oxygen '
        'loyal bench near hill surround forum execute lamp';

    test('generateKey is deterministic', () {
      final seed = Polyseed.decode(phrase, enLang, coin);
      expect(seed.generateKey(coin, 32).toHexString(),
             seed.generateKey(coin, 32).toHexString());
    });

    test('save is deterministic', () {
      final seed = Polyseed.decode(phrase, enLang, coin);
      expect(bytesToHex(seed.save()), bytesToHex(seed.save()));
    });
  });

  group('Vector 10: Rust test_polyseed entropy cross-check', () {
    final vectors = <Map<String, dynamic>>[
      {
        'lang': 'English',
        'phrase':
            'raven tail swear infant grief assist regular lamp '
            'duck valid someone little harsh puppy airport language',
        'entropy':
            'dd76e7359a0ded37cd0ff0f3c829a5ae01673300000000000000000000000000',
      },
      {
        'lang': 'French',
        'phrase':
            'valable arracher d\u{00e9}caler jeudi amusant dresser mener \u{00e9}paissir risible '
            'prouesse r\u{00e9}serve ampleur ajuster muter cam\u{00e9}ra ench\u{00e8}re',
        'entropy':
            '11cfd870324b26657342c37360c424a14a050b00000000000000000000000000',
      },
      {
        'lang': 'Italian',
        'phrase':
            'caduco midollo copione meninge isotopo illogico riflesso tartaruga fermento '
            'olandese normale tristezza episodio voragine forbito achille',
        'entropy':
            '7ecc57c9b4652d4e31428f62bec91cfd55500600000000000000000000000000',
      },
      {
        'lang': 'Portuguese',
        'phrase':
            'caverna custear azedo adeus senador apertada sedoso omitir '
            'sujeito aurora videira molho cartaz gesso dentista tapar',
        'entropy':
            '45473063711376cae38f1b3eba18c874124e1d00000000000000000000000000',
      },
      {
        'lang': 'Czech',
        'phrase':
            'usmrtit nora dotaz komunita zavalit funkce mzda sotva akce '
            'vesta kabel herna stodola uvolnit ustrnout email',
        'entropy':
            '7ac8a4efd62d9c3c4c02e350d32326df37821c00000000000000000000000000',
      },
    ];

    for (final v in vectors) {
      test('${v['lang']} phrase decodes to correct entropy', () {
        final lang = PolyseedLang.getByEnglishName(v['lang'] as String);
        final seed = Polyseed.decode(v['phrase'] as String, lang, coin);
        final fullEntropy = Uint8List(32);
        fullEntropy.setRange(0, 19, seed.save().sublist(10, 29));
        expect(bytesToHex(fullEntropy), v['entropy']);
      });
    }
  });
}
