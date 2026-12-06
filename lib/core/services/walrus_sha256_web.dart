import 'dart:convert';
import 'dart:js_interop';

@JS('verifyWalrusProofSha256')
external JSPromise<JSString> _jsVerifyWalrusProofSha256(
  JSString blobId,
  JSString expectedSha256,
  JSString backendUrl,
);

Future<Map<String, dynamic>> verifyWalrusProofInBrowser({
  required String blobId,
  required String expectedSha256,
  required String backendUrl,
}) async {
  final raw = (await _jsVerifyWalrusProofSha256(
    blobId.toJS,
    expectedSha256.toJS,
    backendUrl.toJS,
  ).toDart)
      .toDart;
  final decoded = jsonDecode(raw);
  if (decoded is Map<String, dynamic>) {
    return decoded;
  }
  return {'error': 'Invalid verification response'};
}
