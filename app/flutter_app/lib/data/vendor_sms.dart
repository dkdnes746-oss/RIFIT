import 'dart:convert';

import 'models.dart';
import 'vendor_bids.dart';

enum VendorSmsSampleNumber {
  first('샘플 번호 1', '010-••••-0001'),
  second('샘플 번호 2', '010-••••-0002');

  const VendorSmsSampleNumber(this.label, this.masked);
  final String label;
  final String masked;
}

String vendorSmsPreviewKey((String, String) scope) =>
    'rifit.vendor.sms-preview.v1.${Uri.encodeComponent(jsonEncode([scope.$1, scope.$2]))}';

class VendorSmsSettings {
  const VendorSmsSettings({
    required this.number,
    required this.enabled,
    required this.targets,
    required this.fields,
  });

  final VendorSmsSampleNumber number;
  final bool enabled;
  final Set<BidKind> targets;
  final Set<String> fields;

  Set<BidKind> allowedTargets({required bool privateAccess}) {
    if (!enabled || fields.isEmpty) return const {};
    return {...targets}
      ..removeWhere((kind) => kind == BidKind.private && !privateAccess);
  }

  VendorSmsSettings disable() => VendorSmsSettings(
    number: number,
    enabled: false,
    targets: targets,
    fields: fields,
  );

  String encode() => jsonEncode({
    'number': number.name,
    'enabled': enabled,
    'targets': targets.map((target) => target.name).toList(),
    'fields': fields.toList(),
  });

  static VendorSmsSettings? decode(String? raw) {
    if (raw == null) return null;
    try {
      final data = jsonDecode(raw);
      if (data is! Map<String, dynamic>) return null;
      final number = VendorSmsSampleNumber.values
          .where((number) => number.name == data['number'])
          .firstOrNull;
      if (number == null || data['enabled'] is! bool) return null;
      final targets = data['targets'];
      final fields = data['fields'];
      if (targets is! List || fields is! List) return null;
      return VendorSmsSettings(
        number: number,
        enabled: data['enabled'] as bool,
        targets: BidKind.values
            .where((kind) => targets.contains(kind.name))
            .toSet(),
        fields: vendorBidFields.where(fields.contains).toSet(),
      );
    } on FormatException {
      return null;
    }
  }
}
