import 'dart:convert';

import 'models.dart';
import 'vendor_bids.dart';

typedef VendorBidKey = (BidKind, String);

class VendorBidFavorites {
  VendorBidFavorites({this.read, this.write});

  final String? Function()? read;
  final void Function(String)? write;
  var _items = <VendorBidKey>{};

  Set<VendorBidKey> get items {
    try {
      final raw = read?.call();
      if (raw == null) return _items;
      if (jsonDecode(raw) case final List<dynamic> rows) {
        _items = {
          for (final row in rows)
            if (row case [final String name, final String id])
              for (final kind in BidKind.values)
                if (kind.name == name && id.isNotEmpty) (kind, id),
        };
      }
    } catch (_) {
      // Keep the current session usable if browser storage cannot be read.
    }
    return _items;
  }

  bool toggle(VendorBidNotice notice) {
    final key = (notice.kind, notice.id);
    final next = {...items};
    final saved = next.add(key);
    if (!saved) next.remove(key);
    write?.call(jsonEncode([
      for (final (kind, id) in next) [kind.name, id],
    ]));
    _items = next;
    return saved;
  }
}
