// Web implementation: consumes the early parallel /api/markets fetch launched
// in web/index.html while Flutter WASM was downloading and initializing.
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

Future<String?> consumePrefetchedMarketsJson() async {
  try {
    final win = web.window as JSObject;
    final bag = win.getProperty('__pulsPrefetch'.toJS);
    if (bag == null || bag.isUndefinedOrNull) return null;
    final bagObj = bag as JSObject;
    final promise = bagObj.getProperty('markets'.toJS);
    if (promise == null || promise.isUndefinedOrNull) return null;
    // Consume once so subsequent pulls refresh live from the network.
    bagObj.setProperty('markets'.toJS, null);
    final res = await (promise as JSPromise<JSAny?>).toDart;
    if (res == null || res.isUndefinedOrNull) return null;
    final text = (res as JSString).toDart;
    return text.isNotEmpty ? text : null;
  } catch (_) {
    return null;
  }
}
