import 'package:flutter_test/flutter_test.dart';
import 'package:puls/core/services/walrus_proof_service.dart';
import 'package:puls/data/models/creator_signal.dart';

WalrusProofRecord proof(Map<String, dynamic> fields) =>
    WalrusProofRecord.fromJson({
      'marketId': '0',
      'walrusBlobId': 'blob',
      'suiTxDigest': 'digest',
      ...fields,
    });

void main() {
  test('record labels distinguish Arc anchors and each storage network', () {
    final record = proof({
      'suiNetwork': 'mainnet',
      'walrusNetwork': 'mainnet',
    });
    expect(record.networkLabel,
        'Arc Testnet · Sui Mainnet + Walrus Mainnet');
    expect(
        proof({'suiscanTxUrl': 'https://suiscan.xyz/testnet/tx/digest'})
            .suiNetworkLabel,
        'Sui Testnet');
    expect(proof({}).networkLabel, contains('network unspecified'));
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
