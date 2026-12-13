import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puls/app/puls_app.dart';
import 'package:puls/app/puls_app_state.dart';
import 'package:puls/core/network/arc_network.dart';
import 'package:puls/core/theme/app_theme.dart';
import 'package:puls/core/widgets/arc_network_selector.dart';
import 'package:puls/data/mock/mock_market_repository.dart';
import 'package:puls/data/models/market.dart';
import 'package:puls/features/market/pari/pari_markets_screen.dart';
import 'package:puls/features/onboarding/onboarding_flags.dart';
import 'package:puls/features/shell/puls_shell.dart';
import 'package:puls/features/shell/web_shell.dart';
import 'package:puls/features/wallet/wallet_service.dart';

import 'pari_api_test.dart' as fixtures;

class _Markets extends PulsAppState {
  _Markets() : super(mockRepo: MockMarketRepository()) {
    reduceMotionOverride = true;
  }
  @override
  FeedStatus get feedStatus => FeedStatus.loaded;
  @override
  set feedStatus(FeedStatus _) {}
  @override
  List<Market> get feedMarkets => mockRepo.markets;
  @override
  List<Market> get markets => mockRepo.markets;
  @override
  List<String> get categories => mockRepo.categories;
}

class _Wallet extends ChangeNotifier implements WalletService {
  @override
  WalletState get state => const WalletState();
  @override
  Future<Map<String, dynamic>> getSignals({String? creatorUserId}) async =>
      {'signals': []};
  @override
  Future<Map<String, dynamic>> getAgentRoster() async => {'agents': []};
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _host(Widget page) => WalletServiceScope(
      service: _Wallet(),
      child: PulsStateScope(
        notifier: _Markets(),
        child: MaterialApp(theme: PulsTheme.dark(), home: page),
      ),
    );

/// Exercise the production client path: injecting a PariApiClient hides the
/// network control, so intercept HTTP while allowing each switch to create one.
http.Client _api(List<int> loadedChains) => MockClient((request) async {
      final chain =
          int.tryParse(request.url.queryParameters['chainId'] ?? '') ?? 5042002;
      final factory = request.url.queryParameters['factory'] ??
          '0xa7d3cdf467d1593206458a3cec725a3368312bee';
      final market = fixtures.market()
        ..['id'] = 1
        ..['question'] = 'Will this network settle the prediction?';
      final path = request.url.path;
      Object response = <String, dynamic>{};
      if (path == '/api/pari/status') {
        response = fixtures.status()
          ..['chainId'] = chain
          ..['factory'] = factory;
      } else if (path == '/api/pari/factory') {
        response = fixtures.factory()
          ..['chainId'] = chain
          ..['factory'] = factory;
      } else if (path == '/api/pari/markets') {
        loadedChains.add(chain);
        response = {
          'ok': true,
          'total': 1,
          'items': [market]
        };
      } else if (path.startsWith('/api/pari/markets/')) {
        response = {'ok': true, 'market': market};
      } else if (path == '/api/markets') {
        response = [];
      }
      return http.Response(jsonEncode(response), 200,
          headers: {'content-type': 'application/json'});
    });

Future<void> _frame(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 300));
  await tester
      .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  await tester.pump(const Duration(milliseconds: 300));
}

void _checkControl(WidgetTester tester, double width) {
  expect(find.byType(ArcNetworkSelector), findsOneWidget,
      reason: 'The shell and market screen share one network control.');
  final selector = find.byType(ArcNetworkSelector).first;
  final rect = tester.getRect(selector);
  expect(rect.left, greaterThanOrEqualTo(0));
  expect(rect.right, lessThanOrEqualTo(width));
  expect(rect.top, greaterThanOrEqualTo(0));
  for (final network in ['mainnet', 'testnet']) {
    final button = find.byKey(ValueKey('arc-network-$network')).first;
    expect(button.hitTestable(), findsOneWidget);
    expect(tester.getSize(button).height, greaterThanOrEqualTo(38));
  }
  expect(tester.takeException(), isNull);
}

void _captureLayoutErrors() {
  final original = FlutterError.onError;
  FlutterError.onError = (details) {
    debugPrint('Responsive layout diagnostic: ${details.toString()}');
    original?.call(details);
  };
  addTearDown(() => FlutterError.onError = original);
}

void main() {
  setUp(() {
    ArcNetworkController.instance.select(ArcNetwork.testnet);
    OnboardingFlags.markWelcomeSeen();
  });

  for (final width in [600.0, 900.0, 1280.0, 1440.0]) {
    testWidgets('WebShell network control fits and switches at $width',
        (tester) async {
      _captureLayoutErrors();
      await tester.binding.setSurfaceSize(Size(width, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await http.runWithClient(() async {
        await tester.pumpWidget(_host(const WebShell()));
        await _frame(tester);
        _checkControl(tester, width);
        await tester
            .tap(find.byKey(const ValueKey('arc-network-mainnet')).first);
        await _frame(tester);
        expect(ArcNetworkController.instance.chainId, 5042);
        _checkControl(tester, width);
        await tester
            .tap(find.byKey(const ValueKey('arc-network-testnet')).first);
        await _frame(tester);
        expect(ArcNetworkController.instance.chainId, 5042002);
        _checkControl(tester, width);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 2));
      }, () => _api([]));
    });
  }

  for (final width in [320.0, 390.0]) {
    testWidgets('mobile shell exposes both networks at $width', (tester) async {
      _captureLayoutErrors();
      await tester.binding.setSurfaceSize(Size(width, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await http.runWithClient(() async {
        await tester.pumpWidget(_host(const PulsShell()));
        await _frame(tester);
        _checkControl(tester, width);
        await tester
            .tap(find.byKey(const ValueKey('arc-network-mainnet')).first);
        await _frame(tester);
        expect(ArcNetworkController.instance.chainId, 5042);
        _checkControl(tester, width);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 2));
      }, () => _api([]));
    });
  }

  for (final width in [320.0, 390.0, 600.0, 900.0, 1280.0, 1440.0]) {
    testWidgets(
        'pushed market network control fits and reloads chain at $width',
        (tester) async {
      final loadedChains = <int>[];
      _captureLayoutErrors();
      await tester.binding.setSurfaceSize(Size(width, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await http.runWithClient(() async {
        await tester.pumpWidget(MaterialApp(
          theme: PulsTheme.dark(),
          home: Builder(
              builder: (context) => Scaffold(
                    body: TextButton(
                      onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) => const PariMarketsScreen())),
                      child: const Text('Open markets'),
                    ),
                  )),
        ));
        await tester.tap(find.text('Open markets'));
        await _frame(tester);
        expect(find.byTooltip('Back'), findsOneWidget);
        _checkControl(tester, width);
        expect(loadedChains, contains(5042002));
        await tester.tap(find.byKey(const ValueKey('arc-network-mainnet')));
        await _frame(tester);
        expect(ArcNetworkController.instance.chainId, 5042);
        expect(loadedChains, contains(5042));
        _checkControl(tester, width);
        await tester.tap(find.byKey(const ValueKey('arc-network-testnet')));
        await _frame(tester);
        expect(loadedChains.last, 5042002);
        _checkControl(tester, width);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 2));
      }, () => _api(loadedChains));
    });
  }
}
