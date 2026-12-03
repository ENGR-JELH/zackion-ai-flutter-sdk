import 'package:flutter_test/flutter_test.dart';
import 'package:zackion_ai/src/crypto.dart';

// Throwaway test key — not a real Zackion key.
const testKey =
    '00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff';

// Produced by Zackion AI's own lib/crypto.ts `encrypt(testKey, …)` (Node).
const serverCiphertext =
    'LqjmIgozrSGfeu7WAZ3S3mnp0dwGL8dASz/cPAo3In6m8s+0HnY9mGWjybVsMhj2wDo1CnxY8YPGEBB/ueZqswuc7xoTAzUdM5+f9UHGxAG1uDZHtfR9XSZBnLaiSp5f7Ionbw==';

void main() {
  test('decrypts a payload encrypted by the server', () async {
    final out = await ZackionCipher(testKey).decryptJson(serverCiphertext);
    expect(out, {
      'text': 'Hello 👋 kumusta',
      'done': true,
      'conversationId': 'conv_123456'
    });
  });

  test('round-trips its own payloads with a fresh IV each time', () async {
    final c = ZackionCipher(testKey);
    final a =
        await c.encryptJson({'message': 'hi', 'visitorId': 'visitor_abc123'});
    final b =
        await c.encryptJson({'message': 'hi', 'visitorId': 'visitor_abc123'});
    expect(a, isNot(b));
    expect(await c.decryptJson(a),
        {'message': 'hi', 'visitorId': 'visitor_abc123'});
  });

  test('rejects a tampered payload', () async {
    final c = ZackionCipher(testKey);
    final enc = await c.encryptJson({'x': 1});
    final tampered =
        '${enc.substring(0, 20)}${enc[20] == 'A' ? 'B' : 'A'}${enc.substring(21)}';
    expect(() => c.decryptJson(tampered), throwsA(anything));
  });

  test('rejects a bad key', () {
    expect(() => ZackionCipher('abc'), throwsFormatException);
  });
}
