import 'package:flutter/foundation.dart';

import 'workspace_preview_storage.dart';

abstract interface class BuyerFavoriteStore {
  Future<Set<String>> load();
  Future<void> save(String companyId, bool saved);
}

class MemoryBuyerFavoriteStore implements BuyerFavoriteStore {
  final _ids = <String>{};

  @override
  Future<Set<String>> load() async => {..._ids};

  @override
  Future<void> save(String companyId, bool saved) async {
    saved ? _ids.add(companyId) : _ids.remove(companyId);
  }
}

class PreviewBuyerFavoriteStore implements BuyerFavoriteStore {
  const PreviewBuyerFavoriteStore(this.storage);

  final WorkspacePreviewStorage storage;

  @override
  Future<Set<String>> load() async =>
      ((await storage.read('favorites'))['ids'] as List? ?? const [])
          .whereType<String>()
          .toSet();

  @override
  Future<void> save(String companyId, bool saved) async {
    final ids = await load();
    saved ? ids.add(companyId) : ids.remove(companyId);
    await storage.write('favorites', {'ids': ids.toList()});
  }
}

class BuyerFavorites extends ChangeNotifier {
  BuyerFavoriteStore? _store;
  int _scope = 0;
  final _pending = <String>{};
  Set<String> _ids = {};
  bool loading = false;
  bool ready = false;
  bool loadFailed = false;

  Set<String> get companyIds => Set.unmodifiable(_ids);
  bool get available => _store != null;
  bool contains(String companyId) => _ids.contains(companyId);
  bool canToggle(String companyId) => ready && !_pending.contains(companyId);

  void useStore(BuyerFavoriteStore? store) {
    _scope++;
    _store = store;
    _pending.clear();
    _ids = {};
    loading = ready = loadFailed = false;
    notifyListeners();
  }

  Future<void> load() async {
    final store = _store;
    if (store == null || loading || ready) return;
    final scope = _scope;
    loading = true;
    loadFailed = false;
    notifyListeners();
    try {
      final ids = await store.load();
      if (scope != _scope) return;
      _ids = {...ids};
      ready = true;
    } catch (_) {
      if (scope == _scope) loadFailed = true;
    } finally {
      if (scope == _scope) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<bool> toggle(String companyId) async {
    final store = _store;
    if (store == null || !canToggle(companyId)) return false;
    final scope = _scope;
    final saved = !contains(companyId);
    _pending.add(companyId);
    notifyListeners();
    try {
      await store.save(companyId, saved);
      if (scope != _scope) return false;
      saved ? _ids.add(companyId) : _ids.remove(companyId);
      return true;
    } catch (_) {
      return false;
    } finally {
      if (scope == _scope) {
        _pending.remove(companyId);
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _scope++;
    _store = null;
    super.dispose();
  }
}
