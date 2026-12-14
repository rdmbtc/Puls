/// Trusted deployment identity. API replies may describe a deployment but may
/// never select an arbitrary approval spender or wallet chain.
class PariConfig {
  const PariConfig({
    this.chainId =
        const int.fromEnvironment('PULS_PARI_CHAIN_ID', defaultValue: 5042002),
    this.factoryAddress =
        const String.fromEnvironment('PULS_PARI_FACTORY_ADDRESS'),
  });

  final int chainId;
  final String factoryAddress;

  static const testnetFactory = '0xa7d3cdf467d1593206458a3cec725a3368312bee';
  static const mainnetFactory = '0x0a8deb889ba2d2b371db96b8b2ba6aed1c50ac5d';
  // Historical deployment: lacks multiplierBps and createMarkets.
  static const legacyTestnetFactory =
      '0x6de2a2af6a3523fe09348e400e6524b9bd94b7ec';
  static const usdc = '0x3600000000000000000000000000000000000000';

  bool get isTestnet => chainId == 5042002;
  String get trustedFactory {
    if (chainId != 5042002 && chainId != 5042) {
      throw const FormatException('Unsupported Arc chain.');
    }
    final address =
        factoryAddress.isEmpty && isTestnet ? testnetFactory : factoryAddress;
    if (address.toLowerCase() == (isTestnet ? mainnetFactory : testnetFactory) ||
        !isEvmAddress(address) ||
        address.toLowerCase() == zeroAddress ||
        address.toLowerCase() == legacyTestnetFactory ||
        address.toLowerCase() == '0x92c2fd35c0f1a501993be8e0fdae7caa34a8b80b') {
      throw const FormatException(
          'Configure a trusted pari-mutuel factory for this chain.');
    }
    return address.toLowerCase();
  }

  String get rpcUrl =>
      isTestnet ? 'https://rpc.testnet.arc.io' : 'https://rpc.mainnet.arc.io';
  String get explorerUrl =>
      isTestnet ? 'https://explorer.testnet.arc.io' : 'https://explorer.arc.io';
  String get networkLabel => isTestnet ? 'Arc Testnet' : 'Arc Mainnet';

  static const zeroAddress = '0x0000000000000000000000000000000000000000';
  static bool isEvmAddress(String value) =>
      RegExp(r'^0x[0-9a-fA-F]{40}$').hasMatch(value);
}

/// Parse a user-entered USDC decimal without ever using binary floating point.
String pariUsdcUnits(String amount) {
  if (!RegExp(r'^(0|[1-9][0-9]*)(\.[0-9]{1,6})?$').hasMatch(amount)) {
    throw const FormatException('Enter USDC with at most 6 decimal places.');
  }
  final parts = amount.split('.');
  final units = BigInt.parse(parts[0]) * BigInt.from(1000000) +
      BigInt.parse((parts.length == 2 ? parts[1] : '').padRight(6, '0'));
  if (units <= BigInt.zero || units >= (BigInt.one << 256)) {
    throw const FormatException(
        'USDC amount must be positive and fit uint256.');
  }
  return units.toString();
}
