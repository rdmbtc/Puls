import '../../core/network/arc_network.dart';

/// Immutable value object describing a settled creator payment, shared by the
/// Alpha-unlock, tip, and copy flows so they converge on one receipt UI.
///
/// The backend may not yet return on-chain proof fields (`receipt`/`receiptId`
/// and `sellerExplorerUrl`). [fromResponse] tolerates their absence so the
/// celebratory sheet still renders — it simply hides the proof block.
class PaymentReceipt {
  const PaymentReceipt({
    required this.amountUsd,
    required this.creatorHandle,
    required this.live,
    this.network,
    this.receiptId,
    this.sellerExplorerUrl,
  });

  /// Amount paid, in USD/USDC.
  final double amountUsd;

  /// Display handle of the forecaster being paid, e.g. `@alphawolf`.
  final String creatorHandle;

  /// Whether the payment actually settled on-chain (vs. a launch-gated preview
  /// where the user is not charged).
  final bool live;
  final ArcNetwork? network;

  /// Circle settlement receipt id (a UUID), shown as a copyable chip.
  final String? receiptId;

  /// Explorer URL for the *seller's address* page (NOT a tx hash — Circle
  /// Gateway settles in batches so `settle()` returns a UUID, not a tx hash).
  final String? sellerExplorerUrl;

  /// True when we have a verifiable Circle receipt to surface.
  bool get hasProof => receiptId != null;

  /// Builds a receipt from a pay-endpoint response, tolerating missing fields.
  factory PaymentReceipt.fromResponse(
    Map<String, dynamic> res, {
    required double amountUsd,
    required String creatorHandle,
  }) {
    final receipt = res['receipt'];
    final receiptMap = receipt is Map
        ? receipt.cast<String, dynamic>()
        : const <String, dynamic>{};
    final networks = ArcNetwork.values.where(
      (network) => network.matches(res) && network.matches(receiptMap),
    );
    // Legacy responses without chain metadata keep a generic Arc label.
    final network = networks.length == 1 ? networks.single : null;
    final rawId = res['receiptId'] ?? receiptMap['id'];
    final rawSeller =
        res['sellerExplorerUrl'] ?? receiptMap['sellerExplorerUrl'];
    final id = rawId?.toString();
    final seller = rawSeller?.toString();
    final host = seller == null ? null : Uri.tryParse(seller)?.host;
    final validSeller = switch (network) {
      ArcNetwork.mainnet => host == 'explorer.arc.io',
      ArcNetwork.testnet =>
        host == 'testnet.arcscan.app' || host == 'explorer.testnet.arc.io',
      null => networks.isNotEmpty,
    };
    final live =
        res['live'] == true || (res['ok'] == true && res['live'] != false);
    return PaymentReceipt(
      amountUsd: amountUsd,
      creatorHandle: creatorHandle,
      live: live,
      network: network,
      receiptId: networks.isNotEmpty && id != null && id.isNotEmpty ? id : null,
      sellerExplorerUrl:
          validSeller && seller != null && seller.isNotEmpty ? seller : null,
    );
  }
}
