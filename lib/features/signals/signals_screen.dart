import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../market/signals_marketplace.dart';
import '../shell/web_layout.dart';

/// The shared marketplace is available directly from the primary navigation.
class SignalsScreen extends StatelessWidget {
  const SignalsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          backgroundColor: Colors.transparent,
          title: Text('Signals',
              style: TextStyle(
                  color: context.puls.text, fontWeight: FontWeight.w800)),
        ),
        body: const WebLayout(maxWidth: 900, child: SignalsMarketplace()),
      );
}
