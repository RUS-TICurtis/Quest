import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

class CallCryptoException implements Exception {
  final String message;

  const CallCryptoException(this.message);

  @override
  String toString() => 'CallCryptoException: $message';
}

class DhKeyPair {
  final BigInt privateExponent;
  final BigInt publicValue;
  final Uint8List publicBytes256;
  final String publicHex;
  final String gAHashHex;

  const DhKeyPair({
    required this.privateExponent,
    required this.publicValue,
    required this.publicBytes256,
    required this.publicHex,
    required this.gAHashHex,
  });
}

class AgoraEncryptionMaterial {
  final String encryptionKey;
  final Uint8List encryptionKdfSalt;

  const AgoraEncryptionMaterial({
    required this.encryptionKey,
    required this.encryptionKdfSalt,
  });
}

class E2eKeyMaterial {
  final Uint8List sharedKeyBytes;
  final String keyFingerprint;
  final List<String> emojiFingerprint;
  final String agoraEncryptionKey;
  final Uint8List agoraEncryptionSalt;

  const E2eKeyMaterial({
    required this.sharedKeyBytes,
    required this.keyFingerprint,
    required this.emojiFingerprint,
    required this.agoraEncryptionKey,
    required this.agoraEncryptionSalt,
  });
}

class CallCryptoService {
  /// RFC 3526 Group 14 2048-bit MODP safe prime (512 hex characters).
  static const String dhPrimeHex =
      'FFFFFFFFFFFFFFFFC90FDAA22168C234C4C6628B80DC1CD129024E08'
      '8A67CC74020BBEA63B139B22514A08798E3404DDEF9519B3CD3A431B'
      '302B0A6DF25F14374FE1356D6D51C245E485B576625E7EC6F44C42E9'
      'A637ED6B0BFF5CB6F406B7EDEE386BFB5A899FA5AE9F24117C4B1FE6'
      '49286651ECE45B3DC2007CB8A163BF0598DA48361C55D39A69163FA8'
      'FD24CF5F83655D23DCA3AD961C62F356208552BB9ED529077096966D'
      '670C354E4ABC9804F1746C08CA18217C32905E462E36CE3BE39E772C'
      '180E86039B2783A2EC07A28FB5C55DF06F4C52C9DE2BCBF695581718'
      '3995497CEA956AE515D2261898FA051015728E5A8AACAA68FFFFFFFF'
      'FFFFFFFF';

  static final BigInt dhPrime = BigInt.parse(dhPrimeHex, radix: 16);
  static final BigInt dhGenerator = BigInt.from(3);
  static final BigInt dhMinBound = BigInt.one << (2048 - 64);
  static final BigInt dhMaxBound = dhPrime - dhMinBound;
  static final BigInt _emojiMod = BigInt.from(333);

  /// Deterministic 333-emoji table for 4-emoji call verification fingerprints.
  static const List<String> emojiTable = [
    '😀', '😁', '😂', '😃', '😄', '😅', '😆', '😇', '😈', '😉', '😊', '😋', '😌', '😍', '😎',
    '😏', '😐', '😑', '😒', '😓', '😔', '😕', '😖', '😗', '😘', '😙', '😚', '😛', '😜', '😝',
    '😞', '😟', '😠', '😡', '😢', '😣', '😤', '😥', '😦', '😧', '😨', '😩', '😪', '😫', '😬',
    '😭', '😮', '😯', '😰', '😱', '😲', '😳', '😴', '😵', '😶', '😷', '😸', '😹', '😺', '😻',
    '😼', '😽', '😾', '😿', '🙀', '🙅', '🙆', '🙇', '🙈', '🙉', '🙊', '🙋', '🙌', '🙍', '🙎',
    '🙏', '🚀', '🚁', '🚂', '🚃', '🚄', '🚅', '🚆', '🚇', '🚈', '🚉', '🚊', '🚋', '🚌', '🚍',
    '🚎', '🚏', '🚐', '🚑', '🚒', '🚓', '🚔', '🚕', '🚖', '🚗', '🚘', '🚙', '🚚', '🚛', '🚜',
    '🚝', '🚞', '🚟', '🚠', '🚡', '🚢', '🚣', '🚤', '🚥', '🚦', '🚧', '🚨', '🚩', '🚪', '🚫',
    '🚲', '🚴', '🚵', '🚶', '🚸', '🚹', '🚺', '🚻', '🚼', '🚽', '🚾', '🚿', '🛀', '🛁', '🛂',
    '🛃', '🛄', '🛅', '🍇', '🍈', '🍉', '🍊', '🍋', '🍌', '🍍', '🍎', '🍏', '🍐', '🍑', '🍒',
    '🍓', '🍔', '🍕', '🍖', '🍗', '🍘', '🍙', '🍚', '🍛', '🍜', '🍝', '🍞', '🍟', '🍠', '🍡',
    '🍢', '🍣', '🍤', '🍥', '🍦', '🍧', '🍨', '🍩', '🍪', '🍫', '🍬', '🍭', '🍮', '🍯', '🍰',
    '🍱', '🍲', '🍳', '🍴', '🍵', '🍶', '🍷', '🍸', '🍹', '🍺', '🍻', '🍼', '🎀', '🎁', '🎂',
    '🎃', '🎄', '🎅', '🎆', '🎇', '🎈', '🎉', '🎊', '🎋', '🎌', '🎍', '🎎', '🎏', '🎐', '🎑',
    '🎒', '🎓', '🎠', '🎡', '🎢', '🎣', '🎤', '🎥', '🎦', '🎧', '🎨', '🎩', '🎪', '🎫', '🎬',
    '🎭', '🎮', '🎯', '🎰', '🎱', '🎲', '🎳', '🎴', '🎵', '🎶', '🎷', '🎸', '🎹', '🎺', '🎻',
    '🎼', '🎽', '🎾', '🎿', '🏀', '🏁', '🏂', '🏃', '🏄', '🏆', '🏇', '🏈', '🏉', '🏊', '🏠',
    '🏡', '🏢', '🏣', '🏤', '🏥', '🏦', '🏧', '🏨', '🏩', '🏪', '🏫', '🏬', '🏭', '🏮', '🏯',
    '🏰', '🐀', '🐁', '🐂', '🐃', '🐄', '🐅', '🐆', '🐇', '🐈', '🐉', '🐊', '🐋', '🐌', '🐍',
    '🐎', '🐏', '🐐', '🐑', '🐒', '🐓', '🐔', '🐕', '🐖', '🐗', '🐘', '🐙', '🐚', '🐛', '🐜',
    '🐝', '🐞', '🐟', '🐠', '🐡', '🐢', '🐣', '🐤', '🐥', '🐦', '🐧', '🐨', '🐩', '🐪', '🐫',
    '🐬', '🐭', '🐮', '🐯', '🐰', '🐱', '🐲', '🐳', '🐴', '🐵', '🐶', '🐷', '🐸', '🐹', '🐺',
    '🐻', '🐼', '🦊',
  ];

  const CallCryptoService();

  /// Generates an ephemeral 2048-bit DH key pair (`g_a` / `g_b`) and its
  /// `SHA256(g_a)` commitment.
  DhKeyPair generateKeyPair({Random? random}) {
    final rng = random ?? Random.secure();
    while (true) {
      final expBytes = Uint8List(256);
      for (var i = 0; i < expBytes.length; i++) {
        expBytes[i] = rng.nextInt(256);
      }
      final exponent = bytesToBigInt(expBytes);
      if (exponent <= dhMinBound || exponent >= dhMaxBound) {
        continue;
      }

      final publicValue = dhGenerator.modPow(exponent, dhPrime);
      if (!validatePeerPublicKey(publicValue)) {
        continue;
      }

      final publicBytes = bigIntToBytes256(publicValue);
      final publicHex = bytesToHex(publicBytes);
      final gAHashHex = computeGAHash(publicBytes);

      return DhKeyPair(
        privateExponent: exponent,
        publicValue: publicValue,
        publicBytes256: publicBytes,
        publicHex: publicHex,
        gAHashHex: gAHashHex,
      );
    }
  }

  /// Validates that a peer DH public value `gx` satisfies Telegram's safety
  /// bounds: `1 < gx < p - 1` and `2^(2048-64) < gx < p - 2^(2048-64)`.
  bool validatePeerPublicKey(BigInt gx) {
    if (gx <= BigInt.one || gx >= dhPrime - BigInt.one) {
      return false;
    }
    if (gx <= dhMinBound || gx >= dhMaxBound) {
      return false;
    }
    return true;
  }

  /// Validates a 256-byte big-endian encoded peer DH public value.
  bool validatePeerPublicKeyBytes(Uint8List bytes) {
    if (bytes.length != 256) {
      return false;
    }
    return validatePeerPublicKey(bytesToBigInt(bytes));
  }

  /// Computes `SHA256(g_a)` as a 64-char lowercase hex string.
  String computeGAHash(Uint8List gABytes) {
    if (gABytes.length != 256) {
      throw const CallCryptoException('g_a must be exactly 256 bytes');
    }
    return sha256.convert(gABytes).toString().toLowerCase();
  }

  /// Constant-time verification that `SHA256(g_a)` equals [expectedHashHex].
  bool verifyGAHash(Uint8List gABytes, String expectedHashHex) {
    if (gABytes.length != 256) {
      return false;
    }
    final normalizedExpected = expectedHashHex.trim().toLowerCase();
    if (normalizedExpected.length != 64) {
      return false;
    }
    final actual = sha256.convert(gABytes).toString().toLowerCase();
    return _constantTimeAsciiEquals(actual, normalizedExpected);
  }

  /// Computes the 256-byte big-endian DH shared secret `peerPub^exp mod p`.
  Uint8List computeSharedKey(BigInt privateExponent, Uint8List peerPublicBytes) {
    if (privateExponent <= dhMinBound || privateExponent >= dhMaxBound) {
      throw const CallCryptoException('Private DH exponent out of safe bounds');
    }
    if (!validatePeerPublicKeyBytes(peerPublicBytes)) {
      throw const CallCryptoException('Peer DH public value out of safe bounds');
    }
    final peerPublic = bytesToBigInt(peerPublicBytes);
    final shared = peerPublic.modPow(privateExponent, dhPrime);
    if (shared <= BigInt.one) {
      throw const CallCryptoException('Invalid degenerate shared secret');
    }
    return bigIntToBytes256(shared);
  }

  /// Computes Telegram's 64-bit key fingerprint: lower 64 bits (bytes 12..19)
  /// of `SHA1(sharedKey)` as a 16-char lowercase hex string.
  String computeKeyFingerprint(Uint8List sharedKeyBytes) {
    if (sharedKeyBytes.length != 256) {
      throw const CallCryptoException('Shared key must be exactly 256 bytes');
    }
    final digest = sha1.convert(sharedKeyBytes).bytes;
    final lower64 = Uint8List.fromList(digest.sublist(12, 20));
    return bytesToHex(lower64);
  }

  /// Derives Telegram's 4-emoji verification fingerprint from
  /// `SHA256(sharedKey || g_a)` using four 63-bit big-endian chunks `% 333`.
  List<String> deriveEmojiFingerprint(
    Uint8List sharedKeyBytes,
    Uint8List gABytes,
  ) {
    if (sharedKeyBytes.length != 256 || gABytes.length != 256) {
      throw const CallCryptoException(
        'sharedKey and g_a must both be 256 bytes',
      );
    }
    final combined = Uint8List(512)
      ..setAll(0, sharedKeyBytes)
      ..setAll(256, gABytes);
    final digest = sha256.convert(combined).bytes;

    final emojis = <String>[];
    for (var i = 0; i < 4; i++) {
      final chunk = Uint8List.fromList(digest.sublist(i * 8, (i + 1) * 8));
      chunk[0] &= 0x7F; // Clear highest bit to keep unsigned 63-bit integer.
      final value = bytesToBigInt(chunk);
      final index = (value % _emojiMod).toInt();
      emojis.add(emojiTable[index]);
    }
    return List<String>.unmodifiable(emojis);
  }

  /// Derives deterministic Agora `EncryptionMode.aes256Gcm2` key (32-char ASCII)
  /// and non-zero 32-byte KDF salt from the DH shared key.
  AgoraEncryptionMaterial deriveAgoraEncryptionMaterial(
    Uint8List sharedKeyBytes, {
    String callId = '',
  }) {
    if (sharedKeyBytes.length != 256) {
      throw const CallCryptoException('Shared key must be exactly 256 bytes');
    }
    final keySeed = utf8.encode('quest_agora_aes256_key:$callId:');
    final keyInput = Uint8List(keySeed.length + sharedKeyBytes.length)
      ..setAll(0, keySeed)
      ..setAll(keySeed.length, sharedKeyBytes);
    final keyDigest = sha256.convert(keyInput).bytes;
    // 24 bytes base64-encodes cleanly into a 32-byte ASCII key without padding.
    final encryptionKey = base64Encode(keyDigest.sublist(0, 24));

    final saltSeed = utf8.encode('quest_agora_aes256_salt:$callId:');
    final saltInput = Uint8List(saltSeed.length + sharedKeyBytes.length)
      ..setAll(0, saltSeed)
      ..setAll(saltSeed.length, sharedKeyBytes);
    final salt = Uint8List.fromList(sha256.convert(saltInput).bytes);
    if (salt.every((b) => b == 0)) {
      salt[0] = 1;
    }

    return AgoraEncryptionMaterial(
      encryptionKey: encryptionKey,
      encryptionKdfSalt: salt,
    );
  }

  /// Computes the complete E2EE material bundle for an active call.
  E2eKeyMaterial deriveCallMaterial({
    required BigInt privateExponent,
    required Uint8List peerPublicBytes,
    required Uint8List gABytes,
    required String callId,
  }) {
    final sharedKey = computeSharedKey(privateExponent, peerPublicBytes);
    final fingerprint = computeKeyFingerprint(sharedKey);
    final emojis = deriveEmojiFingerprint(sharedKey, gABytes);
    final agora = deriveAgoraEncryptionMaterial(sharedKey, callId: callId);

    return E2eKeyMaterial(
      sharedKeyBytes: sharedKey,
      keyFingerprint: fingerprint,
      emojiFingerprint: emojis,
      agoraEncryptionKey: agora.encryptionKey,
      agoraEncryptionSalt: agora.encryptionKdfSalt,
    );
  }

  Uint8List bigIntToBytes256(BigInt value) {
    if (value < BigInt.zero) {
      throw const CallCryptoException('Cannot encode negative BigInt');
    }
    final result = Uint8List(256);
    var current = value;
    for (var i = 255; i >= 0; i--) {
      result[i] = (current & BigInt.from(0xFF)).toInt();
      current = current >> 8;
    }
    if (current > BigInt.zero) {
      throw const CallCryptoException('BigInt exceeds 256 bytes');
    }
    return result;
  }

  BigInt bytesToBigInt(Uint8List bytes) {
    var result = BigInt.zero;
    for (final byte in bytes) {
      result = (result << 8) | BigInt.from(byte);
    }
    return result;
  }

  String bytesToHex(Uint8List bytes) {
    final buffer = StringBuffer();
    for (final b in bytes) {
      buffer.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  Uint8List hexToBytes(String hex) {
    final clean = hex.trim();
    if (clean.isEmpty || clean.length.isOdd) {
      throw const FormatException('Hex string must have non-empty even length');
    }
    final out = Uint8List(clean.length ~/ 2);
    for (var i = 0; i < out.length; i++) {
      out[i] = int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return out;
  }

  bool _constantTimeAsciiEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
