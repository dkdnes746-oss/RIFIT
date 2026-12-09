import 'package:web/web.dart' as web;

String? readAuthSession(String key) {
  try {
    return web.window.sessionStorage.getItem(key);
  } catch (_) {
    return null;
  }
}

void writeAuthSession(String key, String? value) {
  try {
    final store = web.window.sessionStorage;
    if (value == null) {
      store.removeItem(key);
    } else {
      store.setItem(key, value);
    }
  } catch (_) {
    // Private browsing may disable storage. The session still works in memory.
  }
}

void clearLoginLocation() {
  web.window.history.replaceState(null, '', web.window.location.pathname);
}
