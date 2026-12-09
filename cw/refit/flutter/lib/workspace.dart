import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class WorkspaceError implements Exception {
  const WorkspaceError(this.message, {this.code = '', this.status = 0});
  final String message;
  final String code;
  final int status;
  @override
  String toString() => message;
}

/// Holds only the approved company's session data, in memory.
class Workspace extends ChangeNotifier {
  Workspace({required this.token, http.Client? client, Uri? origin})
    : _client = client ?? http.Client(),
      _origin = origin ?? Uri.base;

  final Future<String> Function() token;
  final http.Client _client;
  final Uri _origin;
  bool _closed = false;
  int _generation = 0;
  Map<String, dynamic> data = {};
  WorkspaceError? error;
  bool loading = false;
  String get role => data['role'] as String? ?? '';
  String get orgId => data['orgId'] as String? ?? '';
  bool get workPro => data['workPro'] == true;
  bool get promoPro => data['promoPro'] == true;

  Future<dynamic> _request(String path, [Map<String, dynamic>? body]) async {
    final headers = {
      'Authorization': 'Bearer ${await token()}',
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
    };
    if (_closed) throw const WorkspaceError('다시 로그인해 주세요.');
    final uri = _origin.resolve('/api/$path');
    try {
      final response =
          await (body == null
                  ? _client.get(uri, headers: headers)
                  : _client.post(uri, headers: headers, body: jsonEncode(body)))
              .timeout(
                Duration(
                  seconds: body?['action'].toString().startsWith('ai.') == true
                      ? 145
                      : 50,
                ),
              );
      if (!response.headers['content-type'].toString().contains(
        'application/json',
      )) {
        throw const WorkspaceError('기업 업무 서버에 연결할 수 없습니다. 잠시 후 다시 시도해 주세요.');
      }
      final payload = jsonDecode(utf8.decode(response.bodyBytes));
      if (payload is! Map<String, dynamic>) {
        throw const WorkspaceError('업무 서버의 응답을 확인할 수 없습니다.');
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final failure = WorkspaceError(
          payload['error']?.toString() ?? '요청을 처리할 수 없습니다.',
          code: payload['code']?.toString() ?? '',
          status: response.statusCode,
        );
        if (!_closed &&
            (failure.code == 'approval_required' || failure.status == 401)) {
          ++_generation;
          data = {};
          loading = false;
          error = failure;
          notifyListeners();
        }
        throw failure;
      }
      return payload['result'];
    } on TimeoutException {
      throw const WorkspaceError('응답 시간이 길어지고 있습니다. 새로고침으로 처리 상태를 확인해 주세요.');
    } on http.ClientException {
      throw const WorkspaceError('서버와 연결이 끊겼습니다. 네트워크 연결을 확인해 주세요.');
    } on FormatException {
      throw const WorkspaceError('서버 응답을 읽을 수 없습니다.');
    }
  }

  Future<void> refresh() async {
    final generation = ++_generation;
    loading = true;
    if (!_closed) notifyListeners();
    try {
      final next = await _request('workspace');
      if (_closed || generation != _generation) return;
      if (next is! Map<String, dynamic> ||
          !{'buyer', 'operator'}.contains(next['role']) ||
          next['orgId'] is! String) {
        throw const WorkspaceError('기업 권한 정보를 확인할 수 없습니다.');
      }
      data = next;
      error = null;
    } catch (e) {
      if (_closed || generation != _generation) return;
      error = e is WorkspaceError
          ? e
          : const WorkspaceError('기업 정보를 불러오지 못했습니다.');
    } finally {
      if (!_closed && generation == _generation) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<dynamic> act(
    String action, [
    Map<String, dynamic> input = const {},
  ]) async {
    final result = await _request('action', {'action': action, 'data': input});
    // Reading a report can consume an allowance. A profile open updates metrics.
    const pureReads = {
      'bids.download',
      'bids.export',
      'directory.search',
      'directory.impressions',
      'directory.favoritesList',
      'directory.detail',
      'commerce.list',
      'bids.detail',
      'bids.revisions',
      'bids.lookupOperator',
      'ai.match',
      'ai.guidance',
    };
    if (!_closed &&
        !pureReads.contains(action) &&
        !action.startsWith('resources.') &&
        !action.startsWith('account.') &&
        !action.startsWith('specialty.')) {
      await refresh();
    }
    return result;
  }

  @override
  void dispose() {
    _closed = true;
    _client.close();
    super.dispose();
  }
}
