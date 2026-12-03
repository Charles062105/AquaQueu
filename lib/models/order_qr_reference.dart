import 'dart:convert';
import 'dart:math';

class OrderQrReference {
  const OrderQrReference._();

  static const payloadPrefix = 'AQUAQUEUE:ORDER:1:';
  static final _tokenPattern = RegExp(r'^[A-Za-z0-9_-]{43}$');

  static String generateToken({Random? random}) {
    final secureRandom = random ?? Random.secure();
    final bytes = List<int>.generate(32, (_) => secureRandom.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  static bool isValidToken(String token) {
    if (!_tokenPattern.hasMatch(token)) return false;
    try {
      return base64Url.decode(base64Url.normalize(token)).length == 32;
    } on FormatException {
      return false;
    }
  }

  static String payloadFor(String token) {
    if (!isValidToken(token)) {
      throw ArgumentError.value(token, 'token', 'Invalid order QR reference.');
    }
    return '$payloadPrefix$token';
  }

  static String? parsePayload(String? payload) {
    if (payload == null || !payload.startsWith(payloadPrefix)) return null;
    final token = payload.substring(payloadPrefix.length);
    return isValidToken(token) ? token : null;
  }
}
