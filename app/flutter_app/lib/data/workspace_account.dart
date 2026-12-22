import 'models.dart';

abstract interface class WorkspaceAccountRepository {
  Future<WorkspaceAccount> readAccount({bool refreshEmail = false});
  Future<void> selectAccountWorkspace(String id);
  Future<WorkspaceInvite> inspectWorkspaceInvite(String code);
}

abstract interface class EmailWorkspaceAuth {
  bool get emailPasswordAuthAvailable;
  Future<void> signInWithEmail(String email, String password);
  Future<void> registerEmail(String name, String email, String password);
  Future<void> sendVerificationEmail();
  Future<void> sendPasswordReset(String email);
}

abstract interface class LocalRoleLoginRepository {
  bool get localRoleLoginAvailable;
  Future<void> signInAsLocalRole(CompanyRole role);
}

class WorkspaceInvite {
  const WorkspaceInvite({required this.name, required this.role});

  final String name;
  final CompanyRole role;
}

class AccountWorkspace {
  const AccountWorkspace({
    required this.id,
    required this.name,
    required this.role,
    required this.pending,
  });

  factory AccountWorkspace.fromJson(Json data) => AccountWorkspace(
    id: data['id'] as String,
    name: data['name'] as String,
    role: CompanyRole.values.byName(data['role'] as String),
    pending: data['status'] == 'pending',
  );

  final String id;
  final String name;
  final CompanyRole role;
  final bool pending;
}

class WorkspaceAccount {
  const WorkspaceAccount({
    required this.emailVerified,
    required this.workspaces,
    this.platformAdmin = false,
    this.subscriptionLimitsApplied = true,
    this.adminSession = false,
  });

  factory WorkspaceAccount.fromJson(Json data) => WorkspaceAccount(
    emailVerified: data['emailVerified'] == true,
    platformAdmin: data['platformAdmin'] == true,
    subscriptionLimitsApplied: data['subscriptionLimitsApplied'] != false,
    adminSession: data['adminSession'] == true,
    workspaces: [
      for (final row in data['workspaces'] as List)
        AccountWorkspace.fromJson(Map<String, dynamic>.from(row as Map)),
    ],
  );

  final bool emailVerified;
  final bool platformAdmin;
  final bool subscriptionLimitsApplied;
  final bool adminSession;
  final List<AccountWorkspace> workspaces;

  Iterable<AccountWorkspace> get available =>
      workspaces.where((workspace) => !workspace.pending);
}
