import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

class PasswordService {
  const PasswordService();

  static const int saltLength = 16;
  static const int iterations = 10000;

  String createSalt() {
    final random = Random.secure();
    final bytes = Uint8List.fromList(
      List<int>.generate(saltLength, (_) => random.nextInt(256)),
    );
    return base64Url.encode(bytes);
  }

  String hashPassword(String password, String salt) {
    final passwordBytes = utf8.encode(password);
    final saltBytes = base64Url.decode(salt);
    final hmac = Hmac(sha256, passwordBytes);
    final result = Uint8List(32);

    for (var block = 1; block <= 1; block++) {
      final input = Uint8List(saltBytes.length + 4);
      input.setAll(0, saltBytes);
      input[saltBytes.length] = (block >> 24) & 0xff;
      input[saltBytes.length + 1] = (block >> 16) & 0xff;
      input[saltBytes.length + 2] = (block >> 8) & 0xff;
      input[saltBytes.length + 3] = block & 0xff;

      var u = hmac.convert(input).bytes;
      final t = Uint8List.fromList(u);
      for (var i = 1; i < iterations; i++) {
        u = hmac.convert(u).bytes;
        for (var j = 0; j < t.length; j++) {
          t[j] ^= u[j];
        }
      }
      result.setAll(0, t);
    }
    return base64Url.encode(result);
  }

  bool verifyPassword(String password, String salt, String hash) =>
      hashPassword(password, salt) == hash;
}
