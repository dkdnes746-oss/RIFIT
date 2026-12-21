import 'models.dart';
import 'repository.dart';

typedef _PlatformCall = Future<Json> Function(String, [Json]);

const adminLoginError = '로그인 정보 또는 관리자 권한을 확인해 주세요.';

abstract interface class AdminCredentialsRepository {
  bool get adminPasswordAvailable;
  Future<void> signInAsAdmin(String alias, String password);
  Future<void> resetAdminPassword(String alias);
}

abstract interface class PlatformAdminRepository {
  PlatformAdminStore get platformAdmin;
  RifitRepository forInspection(String id);
}

class PlatformAdminStore {
  const PlatformAdminStore(this._call);

  final _PlatformCall _call;

  Future<Json> overview(CompanyRole role, {String? cursor}) =>
      _call('platformAdminOverview', {'role': role.name, 'cursor': ?cursor});

  Future<Json> company(String id) =>
      _call('platformAdminCompany', {'companyId': id});

  Future<Json> dart(String id, String action, [Json options = const {}]) =>
      _call('adminDartProfile', {
        ...options,
        'companyId': id,
        'action': action,
      });

  Future<Json> trade(String id, String action, [Json options = const {}]) =>
      _call('adminTradeRelations', {
        ...options,
        'companyId': id,
        'action': action,
      });

  Future<Json> hrNews(String action, [Json options = const {}]) =>
      _call('adminHrNews', {...options, 'action': action});

  Future<String> start(CompanyRole role, {required bool paid}) async {
    final data = await _call('startPlatformInspection', {
      'role': role.name,
      'plan': paid ? 'paid' : 'free',
    });
    return data['id'] as String;
  }
}
