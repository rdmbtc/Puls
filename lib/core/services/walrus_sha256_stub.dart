Future<Map<String, dynamic>> verifyWalrusProofInBrowser({
  required String blobId,
  required String expectedSha256,
  required String backendUrl,
  String? walrusViewUrl,
}) async {
  return {
    'error': 'Browser WebCrypto verification is only available on Flutter Web.',
  };
}
