import 'workspace.dart';

/// Local-only account controls used by the public design previews.
class PreviewAccount {
  PreviewAccount(this.role);
  final String role;
  bool _enabled = true, _withdrawn = false;
  final _seen = <String>{};
  final _joined = DateTime.now().toUtc().subtract(const Duration(days: 20));
  bool get withdrawn => _withdrawn;
  void resetAfterWithdrawal() {
    if (!_withdrawn) return;
    _withdrawn = false;
    _enabled = true;
    _seen.clear();
  }

  Map<String, dynamic> get _settings => {
    'email': role == 'buyer'
        ? 'buyer@hr-example.test'
        : 'operator@bpo-example.test',
    'alertEnabled': _enabled,
    'joinedAt': _joined.toIso8601String(),
  };
  List<Map<String, dynamic>> _notifications() {
    final buyer = role == 'buyer';
    final rows = [
      if (_enabled)
        {
          'id': 'work-$role',
          'title': buyer ? '심사를 기다리는 제안서가 있습니다.' : '참여할 입찰을 확인하세요.',
          'body': buyer
              ? '접수된 제안서의 근거와 평가기준을 비교할 수 있습니다.'
              : '공고 목록에서 마감일과 제출 조건을 확인할 수 있습니다.',
          'at': _joined.add(const Duration(days: 19)).toIso8601String(),
          'route': buyer ? 'review' : 'bids',
        },
      {
        'id': 'account-$role',
        'title': '기업 계정이 승인되었습니다.',
        'body': '이제 소속 기업의 업무 공간에 접근할 수 있습니다.',
        'at': _joined.toIso8601String(),
        'route': null,
      },
    ];
    return [
      for (final row in rows) {...row, 'read': _seen.contains(row['id'])},
    ];
  }

  dynamic execute(String action, Map<String, dynamic> input) {
    if (_withdrawn) {
      throw const WorkspaceError('탈퇴가 완료된 예시 계정입니다.', status: 401);
    }
    switch (action) {
      case 'account.settings':
        return _settings;
      case 'account.saveSettings':
        if (input['alertEnabled'] is! bool) {
          throw const WorkspaceError('알림 설정값을 확인해 주세요.', status: 400);
        }
        _enabled = input['alertEnabled'] as bool;
        return _settings;
      case 'account.notifications':
        final items = _notifications();
        return {
          'items': items,
          'unread': items.where((item) => item['read'] != true).length,
          'alertEnabled': _enabled,
        };
      case 'account.readNotification':
        final key = input['id'];
        if (key is! String ||
            !_notifications().any((item) => item['id'] == key)) {
          throw const WorkspaceError('확인할 수 있는 알림이 없습니다.', status: 404);
        }
        _seen.add(key);
        return {'read': true};
      case 'account.withdraw':
        if (input['confirm'] != true) {
          throw const WorkspaceError('탈퇴 확인이 필요합니다.', status: 400);
        }
        _withdrawn = true;
        return {'withdrawn': true};
      default:
        throw const WorkspaceError('계정 기능을 찾을 수 없습니다.', status: 404);
    }
  }
}
