import 'dart:js_interop';

import 'package:flutter/foundation.dart';

@JS('onedayLoadGoogleMaps')
external JSPromise<JSBoolean> _loadGoogleMaps(
  JSString apiKey,
  JSFunction onAuthFailure,
);

Future<bool> loadOnedayMap(VoidCallback onAuthFailure) async {
  const key = String.fromEnvironment('ONEDAY_MAPS_WEB_KEY');
  if (key.trim().isEmpty) {
    return false;
  }
  try {
    return (await _loadGoogleMaps(
      key.trim().toJS,
      onAuthFailure.toJS,
    ).toDart).toDart;
  } catch (_) {
    return false;
  }
}
