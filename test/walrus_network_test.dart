import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puls/core/services/walrus_proof_service.dart';
import 'package:puls/core/network/arc_network.dart';
import 'package:puls/data/models/creator_signal.dart';

WalrusProofRecord proof(Map<String, dynamic> fields) =>
    WalrusProofRecord.fromJson({
      'marketId': '0',
      'walrusBlobId': 'blob',
      'suiTxDigest': 'digest',
      ...fields,
    });

void main() {
  setUp(() => ArcNetworkController.instance.select(ArcNetwork.testnet));
  tearDown(() => ArcNetworkController.instance.select(ArcNetwork.testnet));

  test('mainnet pins both receipts for market 1 and ignores the testnet feed',
      () async {
    ArcNetworkController.instance.select(ArcNetwork.mainnet);
    final run =
        File('site/public/data/mainnet-memory-run.json').readAsStringSync();
    final client = MockClient((request) async {
      if (request.url.path.endsWith('mainnet-memory-run.json')) {
        return http.Response.bytes(utf8.encode(run), 200);
      }
      expect(request.url.queryParameters['network'], 'mainnet');
      return http.Response(
          jsonEncode({
            'arcChainId': 5042002,
            'totalProofs': 999,
            'proofs': [
              {'walrusBlobId': 'wrong'}
            ],
          }),
          200);
    });
    final data = await WalrusProofService.fetchRecentProofs(client: client);
    expect(data['totalProofs'], 2);
    expect(data['arcChainId'], 5042);
    final records = data['proofs'] as List<WalrusProofRecord>;
    expect(records, hasLength(2));
    expect(
        records.every(
            (p) => p.arcChainId == 5042 && p.marketId == '1' && p.hasArcAnchor),
        isTrue);
    client.close();
  });

  test('absent mainnet run and API yield zero receipts', () async {
    ArcNetworkController.instance.select(ArcNetwork.mainnet);
    final client = MockClient((request) async => http.Response('', 503));
    final data = await WalrusProofService.fetchRecentProofs(client: client);
    expect(data['totalProofs'], 0);
    expect(data['proofs'], isEmpty);
    client.close();
  });
  test('mixed network fields and storage cannot inflate the mainnet total',
      () async {
    ArcNetworkController.instance.select(ArcNetwork.mainnet);
    final run = jsonDecode(
        File('site/public/data/mainnet-memory-run.json').readAsStringSync());
    final a = run['proofs'][0] as Map;
    final b = run['proofs'][1] as Map;
    final client = MockClient((request) async {
      if (request.url.path.endsWith('mainnet-memory-run.json')) {
        final invalid = jsonDecode(jsonEncode(run));
        invalid['proofs'][0]['payload']['arcNetwork'] = 'testnet';
        return http.Response.bytes(utf8.encode(jsonEncode(invalid)), 200);
      }
      return http.Response.bytes(
          utf8.encode(jsonEncode({
            'arcChainId': 5042,
            'totalProofs': 4,
            'proofs': [
              a,
              {...b, 'chainId': 5042002},
              {...b, 'suiNetwork': 'testnet'},
              {
                ...b,
                'walrusViewUrl':
                    'https://aggregator.walrus-testnet.walrus.space/v1/blobs/${b['blobId']}'
              },
            ],
          })),
          200);
    });
    final data = await WalrusProofService.fetchRecentProofs(client: client);
    final proofs = data['proofs'] as List<WalrusProofRecord>;
    expect(proofs.single.walrusBlobId, a['blobId']);
    expect(data['totalProofs'], 1);
    client.close();
  });
  test('record labels distinguish Arc anchors and each storage network', () {
    final record = proof({
      'suiNetwork': 'mainnet',
      'walrusNetwork': 'mainnet',
    });
    expect(record.networkLabel,
        'Arc anchor pending · Sui Mainnet + Walrus Mainnet');
    expect(
        proof({'suiscanTxUrl': 'https://suiscan.xyz/testnet/tx/digest'})
            .suiNetworkLabel,
        'Sui Testnet');
    expect(proof({}).networkLabel, contains('network unspecified'));
  });

  test('Arc anchor chain is independent from the Walrus storage network', () {
    final mainnet = proof({
      'anchorTxHash': '0xanchor',
      'arcChainId': 5042,
      'walrusNetwork': 'testnet',
    });
    expect(mainnet.arcscanTxUrl, 'https://explorer.arc.io/tx/0xanchor');
    expect(mainnet.networkLabel, startsWith('Arc Mainnet'));
    expect(mainnet.storageNetwork, 'testnet');

    final testnet = proof({
      'anchorTxHash': '0xanchor',
      'arc_network': 'testnet',
      'walrusNetwork': 'mainnet',
    });
    expect(testnet.arcscanTxUrl, 'https://testnet.arcscan.app/tx/0xanchor');
    expect(testnet.networkLabel, startsWith('Arc Testnet'));
    expect(testnet.storageNetwork, 'mainnet');
    expect(proof({'anchorTxHash': '0xanchor'}).arcscanTxUrl, isNull);
    expect(proof({}).walrusAggregatorUrl, '/api/walrus/blob/blob');
  });

  test('recent Morse entries resolve the Sui chain from transaction evidence',
      () async {
    final mainnetDigest = List.filled(43, 'A').join();
    final testnetDigest = List.filled(43, 'B').join();
    final requests = <Uri>[];
    final client = MockClient((request) async {
      requests.add(request.url);
      if (request.url.path == '/api/proofs/recent') {
        return http.Response(
            jsonEncode({
              'totalProofs': 2,
              'explorerUrl': 'https://testnet.arcscan.app/address/registry',
              'proofs': [
                {
                  'walrusBlobId': 'first',
                  'morseEntryId': '1',
                  'suiTxDigest': mainnetDigest,
                  'walrusNetwork': 'testnet',
                  'anchorTxHash': '0xanchor'
                },
                {
                  'walrusBlobId': 'second',
                  'morseEntryId': '2',
                  'suiTxDigest': testnetDigest,
                  'walrusNetwork': 'mainnet'
                },
              ],
            }),
            200);
      }
      final mainnet = request.url.host == 'graphql.mainnet.sui.io';
      return http.Response(
          jsonEncode({
            'data': {
              't0': mainnet ? {'digest': mainnetDigest} : null,
              't1': mainnet ? null : {'digest': testnetDigest},
            }
          }),
          200);
    });
    final data = await WalrusProofService.fetchRecentProofs(client: client);
    final proofs = data['proofs'] as List<WalrusProofRecord>;
    expect(requests.length, 3);
    expect(requests.first.queryParameters['network'], 'testnet');
    expect(proofs[0].suiscanTxUrl,
        'https://suiscan.xyz/mainnet/tx/$mainnetDigest');
    expect(proofs[0].storageNetwork, 'testnet');
    expect(proofs[0].arcNetworkLabel, 'Arc Testnet');
    expect(proofs[1].suiscanTxUrl,
        'https://suiscan.xyz/testnet/tx/$testnetDigest');
    expect(proofs[1].storageNetwork, 'mainnet');
    expect(proofs[1].hasArcAnchor, isFalse);
    client.close();
  });

  test('unavailable Sui lookups do not fabricate Morse mainnet explorer links',
      () async {
    final client = MockClient((request) async {
      if (request.url.path == '/api/proofs/recent') {
        return http.Response(
            jsonEncode({
              'arcChainId': 5042002,
              'proofs': [
                {
                  'walrusBlobId': 'unknown',
                  'morseEntryId': '8',
                  'suiTxDigest': List.filled(43, 'C').join(),
                  'walrusNetwork': 'mainnet'
                },
              ]
            }),
            200);
      }
      return http.Response('unavailable', 503);
    });
    final data = await WalrusProofService.fetchRecentProofs(client: client);
    final proof = (data['proofs'] as List<WalrusProofRecord>).single;
    expect(proof.suiscanTxUrl, isNull);
    expect(proof.storageNetwork, 'mainnet');
    client.close();
  });

  test('sealed signal retains explicit Sui and Walrus network metadata', () {
    final seal = WalrusSignalSeal.fromJson({
      'walrusBlobId': 'blob',
      'sha256Hash': '0x1234',
      'suiTxDigest': 'digest',
      'suiNetwork': 'mainnet',
      'walrusNetwork': 'mainnet',
    });
    final record = seal.toProofRecord()!;
    expect(record.suiscanTxUrl, 'https://suiscan.xyz/mainnet/tx/digest');
    expect(record.walrusAggregatorUrl,
        'https://aggregator.walrus-mainnet.walrus.space/v1/blobs/blob');
  });

  test('Walrus URLs retain the actual network of mixed historical records', () {
    for (final network in ['mainnet', 'testnet']) {
      final url =
          'https://aggregator.walrus-$network.walrus.space/v1/blobs/blob';
      final record = proof({'walrusViewUrl': url});
      expect(record.storageNetwork, network);
      expect(record.walrusAggregatorUrl, url);
      expect(record.suiscanTxUrl, isNull);
    }
  });

  test(
      'Sui explorer requires explicit Sui network without inferring from Walrus',
      () {
    for (final network in ['mainnet', 'testnet']) {
      final record = proof({
        'suiNetwork': network,
        'walrusViewUrl':
            'https://aggregator.walrus-mainnet.walrus.space/v1/blobs/blob',
      });
      expect(record.suiscanTxUrl, 'https://suiscan.xyz/$network/tx/digest');
    }
    expect(proof({'suiNetwork': 'devnet'}).suiscanTxUrl, isNull);
    expect(proof({}).suiscanTxUrl, isNull);
  });

  test(
      'explicit explorer is accepted only for the recorded digest on a known network',
      () {
    expect(
        proof({'suiscanTxUrl': 'https://suiscan.xyz/mainnet/tx/digest'})
            .suiscanTxUrl,
        'https://suiscan.xyz/mainnet/tx/digest');
    for (final url in [
      'https://suiscan.xyz/testnet/tx/other',
      'https://example.com/mainnet/tx/digest',
      'http://suiscan.xyz/mainnet/tx/digest',
      'https://suiscan.xyz/devnet/tx/digest',
      'https://suiscan.xyz/mainnet/tx/digest?network=testnet',
    ]) {
      expect(proof({'suiscanTxUrl': url}).suiscanTxUrl, isNull);
    }
  });

  test(
      'explicit storage network is bounded and supplies fallback URL without relabeling existing URL',
      () {
    final record = proof({'walrusNetwork': 'mainnet'});
    expect(record.storageNetwork, 'mainnet');
    expect(record.walrusAggregatorUrl,
        'https://aggregator.walrus-mainnet.walrus.space/v1/blobs/blob');
    expect(proof({'walrusNetwork': 'other'}).storageNetwork, isNull);
    final historical = proof({
      'walrusNetwork': 'mainnet',
      'walrusViewUrl':
          'https://aggregator.walrus-testnet.walrus.space/v1/blobs/blob',
    });
    expect(historical.storageNetwork, 'testnet');
    expect(historical.walrusAggregatorUrl,
        'https://aggregator.walrus-testnet.walrus.space/v1/blobs/blob');
    expect(
        proof({'walrusViewUrl': 'https://untrusted.example/blob'})
            .storageNetwork,
        isNull);
  });
}
