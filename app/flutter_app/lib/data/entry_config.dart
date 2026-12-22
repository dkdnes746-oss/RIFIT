import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

const localQaProject = 'demo-rifit-live-data-qa';
const localRoleAuthApp = 'refit-local-role-login';

bool get isLocalWebPreview =>
    kIsWeb &&
    (Uri.base.scheme == 'http' || Uri.base.scheme == 'https') &&
    const {'127.0.0.1', 'localhost', '::1'}.contains(Uri.base.host);

class EntryConfig {
  const EntryConfig({
    this.showSampleEntries = false,
    this.localRoleLogin = false,
    this.localEmailLogin = false,
    this.publicRolePreview = false,
    this.publicSourceData = false,
  });

  final bool showSampleEntries;
  final bool localRoleLogin;
  final bool localEmailLogin;
  final bool publicRolePreview;
  final bool publicSourceData;
}

final _entryConfig = _readEntryConfig();
Future<EntryConfig> readEntryConfig() => _entryConfig;

Future<EntryConfig> _readEntryConfig() async {
  if (kIsWeb) {
    try {
      final response = await http
          .get(Uri.base.resolve('/entry-config.json'))
          .timeout(const Duration(seconds: 3));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return EntryConfig(
          showSampleEntries: data['showSampleEntries'] == true,
          localRoleLogin: data['localRoleLogin'] == true,
          localEmailLogin: data['localEmailLogin'] == true,
          publicRolePreview: data['publicRolePreview'] == true,
          publicSourceData: data['publicSourceData'] == true,
        );
      }
    } catch (_) {
      // An unavailable setting keeps optional entry points off.
    }
  }
  return const EntryConfig();
}
