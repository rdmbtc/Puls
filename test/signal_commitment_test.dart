import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puls/core/services/signal_commitment.dart';
import 'package:puls/data/models/creator_signal.dart';

void main() {
  test('reads sealed envelope from the record storage network', () async {
    final requests = <String>[];
    final client = MockClient((request) async {
      requests.add(request.url.toString());
      return http.Response(jsonEncode({'plaintextSha256': '0x1234'}), 200);
    });
    final signal = CreatorSignal(
      id: 'signal',
      creatorUserId: 'creator',
      title: 'Forecast',
      priceUsdc: 1,
      status: 'published',
      stance: 'YES',
      thesis: 'Forecast thesis',
      walrusSeal: const WalrusSignalSeal(
        walrusBlobId: 'blob',
        walrusNetwork: 'mainnet',
      ),
    );
    await verifySealedCommitment(signal, client: client);
    expect(requests,
        ['https://aggregator.walrus-mainnet.walrus.space/v1/blobs/blob']);
    client.close();
  });

  // Vector produced by an independent serde_json-compatible encoder (Python
  // json.dumps with ensure_ascii=False, separators=(",", ":")) and SHA-256.
  const thesis =
      'Quote "test" and backslash \\ then newline\nthen tab\there.\n'
      'Unicode: 22°C, café, 📈. Control: \u0001 end.';
  final sources = [
    {
      'title': 'Guangzhou 7-day forecast',
      'url': 'https://weather.com/gz',
      'source': 'weather.com',
    },
    {
      'title': 'ECMWF ensemble',
      'url': 'https://ecmwf.int/e?x=1&y=2',
      'source': 'ecmwf.int',
      'rank': 2,
    },
  ];
  const expectedHash =
      '0xe690075b71000e9d9159fb68e5365cd1b873aaa79d10e8c8d49b80442fa5b440';

  test('rebuilds the sealed plaintext byte for byte', () {
    final json = canonicalSealedSignalJson(
      signalId: '2e4af054-9b3f-4394-b582-48180ae17f5f',
      stance: 'yes',
      thesis: thesis,
      sources: sources,
    );
    expect(
      json,
      '{"schema":"puls.walrus-sealed-signal.v1",'
      '"signalId":"2e4af054-9b3f-4394-b582-48180ae17f5f",'
      '"stance":"YES",'
      '"thesis":"Quote \\"test\\" and backslash \\\\ then newline\\nthen tab\\there.\\n'
      'Unicode: 22°C, café, 📈. Control: \\u0001 end.",'
      '"sources":[{"title":"Guangzhou 7-day forecast","url":"https://weather.com/gz",'
      '"source":"weather.com"},{"title":"ECMWF ensemble",'
      '"url":"https://ecmwf.int/e?x=1&y=2","source":"ecmwf.int","rank":2}]}',
    );
    expect('0x${sha256.convert(utf8.encode(json))}', expectedHash);
  });

  test('keeps source key order and serde scalar formatting', () {
    final json = canonicalSealedSignalJson(
      signalId: 's1',
      stance: 'no',
      thesis: 'plain',
      sources: [
        {'z': 1, 'a': true, 'm': null, 'f': 3.0, 'q': 0.25},
      ],
    );
    expect(
      json,
      endsWith('"sources":[{"z":1,"a":true,"m":null,"f":3.0,"q":0.25}]}'),
    );
  });
}
