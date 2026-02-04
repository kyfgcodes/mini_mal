import 'dart:math';

Map<String, String> generatePkcePair() {
  const String chars =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
  final Random random = Random.secure();
  final String codeVerifier = List.generate(
    128,
    (_) => chars[random.nextInt(chars.length)],
  ).join();
  final String codeChallenge = codeVerifier; // For MAL's plain method
  return {
    'code_verifier': codeVerifier,
    'code_challenge': codeChallenge,
  };
}
