import 'dart:js_interop';

import 'package:web/web.dart' as web;

@JS('window.navigation')
external _Navigation? get _navigation;

extension type _Navigation(JSObject _) implements JSObject {
  external bool get canGoBack;
  external _HistoryEntry? get currentEntry;
  external JSArray<_HistoryEntry> entries();
}

extension type _HistoryEntry(JSObject _) implements JSObject {
  external int get index;
  external String? get url;
}

bool backInBrowser({String? expectedLocation}) {
  final navigation = _navigation;
  if (navigation == null || !navigation.canGoBack) return false;
  if (expectedLocation != null) {
    final index = navigation.currentEntry?.index ?? 0;
    if (index < 1) return false;
    final url = navigation.entries().toDart[index - 1].url;
    if (url == null || Uri.parse(url).fragment != expectedLocation) {
      return false;
    }
  }
  web.window.history.back();
  return true;
}
