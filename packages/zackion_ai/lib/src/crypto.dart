import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// AES-256-GCM, byte-compatible with Zackion AI's `lib/crypto.ts`:
/// base64( 12-byte IV ‖ ciphertext ‖ 16-byte tag ), JSON inside.
class ZackionCipher {
  /// [hexKey] is the 64-character hex key from the chatbot config.
  ZackionCipher(String hexKey) : _key = SecretKey(hexToBytes(hexKey));

  static final _algo = AesGcm.with256bits();
  static const _ivLength = 12;
  static const _tagLength = 16;
  final SecretKey _key;

  /// Encrypts [payload] (anything `jsonEncode` accepts).
  Future<String> encryptJson(Object? payload) async {
    final box =
        await _algo.encrypt(utf8.encode(jsonEncode(payload)), secretKey: _key);
    final out = BytesBuilder(copy: false)
      ..add(box.nonce)
      ..add(box.cipherText)
      ..add(box.mac.bytes);
    return base64Encode(out.toBytes());
  }

  /// Decrypts a value produced by the server (or [encryptJson]).
  Future<dynamic> decryptJson(String encoded) async {
    final bytes = base64Decode(encoded.trim());
    if (bytes.length < _ivLength + _tagLength) {
      throw const FormatException('Encrypted payload is too short');
    }
    final box = SecretBox(
      bytes.sublist(_ivLength, bytes.length - _tagLength),
      nonce: bytes.sublist(0, _ivLength),
      mac: Mac(bytes.sublist(bytes.length - _tagLength)),
    );
    final clear = await _algo.decrypt(box, secretKey: _key);
    return jsonDecode(utf8.decode(clear));
  }
}

/// Hex string → bytes (first 32 bytes, like the server's `importKey`).
Uint8List hexToBytes(String hex) {
  final h = hex.trim();
  if (h.length < 64 || !RegExp(r'^[0-9a-fA-F]+$').hasMatch(h)) {
    throw const FormatException('Encryption key must be 64 hex characters');
  }
  final out = Uint8List(32);
  for (var i = 0; i < 32; i++) {
    out[i] = int.parse(h.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}
