import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/platform_admin.dart';
import 'admin_login_form.dart';
import '../data/workspace_account.dart';
import 'workspace_controller.dart';

part 'workspace_access_design.dart';

const _ink = Color(0xFF20262B);
const _charcoal = Color(0xFF182126);
const _teal = Color(0xFF20CDB8);
const _deepTeal = Color(0xFF08796E);
const _muted = Color(0xFF586568);
const _border = Color(0xFFD6DEDE);
const _mint = Color(0xFFEDF7F5);

extension RoleLabel on CompanyRole {
  String get title => this == CompanyRole.buyer ? '사용기업' : '공급기업';
  String get registrationDescription => switch (this) {
    CompanyRole.buyer => 'BPO 업체를 찾거나 업무를 위탁하려는 기업',
    CompanyRole.vendor => 'BPO 서비스를 제공하는 기업',
  };
}

const workspaceAccountPath = '/account';

String accessPath(String path, String? invite) => Uri(
  path: path,
  queryParameters: invite == null ? null : {'invite': invite},
).toString();

class WorkspaceAccessView extends StatefulWidget {
  const WorkspaceAccessView({
    super.key,
    required this.path,
    required this.invite,
    required this.model,
    required this.preview,
    required this.unavailable,
    required this.onHome,
    required this.onSignIn,
    this.onContinueAccount,
    this.onPublicRolePreview,
    this.onOpenRolePreview,
    this.rolePreviewLabel,
    this.showAdmin = true,
    required this.onOpenSample,
    required this.onSample,
  });

  final String path;
  final String? invite;
  final WorkspaceController? model;
  final bool preview;
  final bool unavailable;
  final VoidCallback onHome;
  final VoidCallback? onSignIn;
  final VoidCallback? onContinueAccount;
  final ValueChanged<CompanyRole>? onPublicRolePreview;
  final VoidCallback? onOpenRolePreview;
  final String? rolePreviewLabel;
  final bool showAdmin;
  final VoidCallback? onOpenSample;
  final ValueChanged<CompanyRole> onSample;

  @override
  State<WorkspaceAccessView> createState() => _WorkspaceAccessViewState();
}

class _WorkspaceAccessViewState extends State<WorkspaceAccessView> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _passwordAgain = TextEditingController();
  final _company = TextEditingController();
  late final _code = TextEditingController(text: widget.invite);
  ({String code, WorkspaceInvite ticket})? _checkedInvite;
  CompanyRole? _role;
  bool _enteringCompany = false;
  bool _acknowledged = false;
  bool _verificationResent = false;
  bool _acceptedInvitation = false;

  WorkspaceController? get _model => widget.model;
  bool get _busy => _model?.busy == true;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _passwordAgain.dispose();
    _company.dispose();
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (title, description, content) = _contents(context);
    return _CredentialPage(
      title: title,
      description: description,
      onHome: widget.onHome,
      content: content,
      beforeTitle:
          widget.showAdmin &&
              (widget.path == '/admin' ||
                  (widget.path == '/login' && widget.invite == null))
          ? SegmentedButton<bool>(
              showSelectedIcon: false,
              expandedInsets: EdgeInsets.zero,
              segments: const [
                ButtonSegment(value: false, label: Text('일반 로그인')),
                ButtonSegment(value: true, label: Text('관리자 로그인')),
              ],
              selected: {widget.path == '/admin'},
              onSelectionChanged: _busy
                  ? null
                  : (selection) =>
                        context.go(selection.single ? '/admin' : '/login'),
            )
          : null,
    );
  }

  (String, String, List<Widget>) _contents(BuildContext context) {
    final model = _model;
    final account = model?.account;
    if (widget.path == '/admin') {
      return (
        '리핏 관리자 로그인',
        '플랫폼 운영 권한이 등록된 계정으로 접속하세요.',
        [
          if (model?.signedIn == true && model?.isDemo != true) ...[
            _notice(adminLoginError),
            if (model!.accountLoadFailed)
              _primary('관리자 권한 다시 확인', () => model.refreshAccount()),
            _signOut(context, model),
          ] else if (widget.unavailable ||
              widget.preview ||
              model?.repository is! AdminCredentialsRepository)
            _notice('현재 관리자 인증을 사용할 수 없습니다.')
          else
            AdminLoginForm(model: model!, onGoogleSignIn: widget.onSignIn),
        ],
      );
    }
    if (widget.path == '/sample') {
      return (
        '리핏 샘플 체험',
        '가상 데이터로 역할별 업무 화면을 둘러보세요.',
        [
          for (final role in CompanyRole.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton(
                onPressed: () => widget.onSample(role),
                child: Text('${role.title} 샘플 체험'),
              ),
            ),
          TextButton(
            onPressed: () => context.go('/login'),
            child: const Text('로그인으로 돌아가기'),
          ),
        ],
      );
    }
    if (model?.signedIn == true && widget.onContinueAccount != null) {
      return (
        '리핏에 로그인',
        '현재 계정으로 소속 기업의 업무 공간을 열 수 있어요.',
        [
          _primary('내 업무 공간 열기', widget.onContinueAccount!),
          _signOut(context, model!),
          ..._publicRolePreviews(),
        ],
      );
    }
    if (model?.signedIn != true || model == null) {
      return _credentials(context, signup: widget.path == '/signup');
    }
    if (account?.adminSession == true && !model.accountLoadFailed) {
      return (
        '플랫폼 관리자 계정',
        '현재 로그인은 플랫폼 운영에 사용됩니다.',
        [_signOut(context, model)],
      );
    }
    if (model.accountLoadFailed) {
      return (
        '회사 권한 확인',
        '계정에 연결된 회사와 역할을 확인한 뒤 업무 화면을 엽니다.',
        [
          _error(context),
          _primary('권한 다시 확인', () => model.refreshAccount()),
          _signOut(context, model),
        ],
      );
    }
    if (account?.emailVerified == false &&
        (model.organization == null || widget.path == '/invite')) {
      return (
        '이메일 확인',
        '이메일로 받은 인증 링크를 연 뒤 아래에서 확인 상태를 갱신하세요.',
        [
          const _SignupSteps(current: 1),
          if (_verificationResent) _notice('인증 메일을 다시 보냈습니다.'),
          if (model.supportsEmailAuth)
            TextButton(
              onPressed: _busy
                  ? null
                  : () async {
                      final sent = await model.sendVerificationEmail();
                      if (mounted) setState(() => _verificationResent = sent);
                    },
              child: const Text('인증 메일 다시 보내기'),
            ),
          _error(context),
          _primary('이메일 상태 다시 확인', () => model.refreshAccount()),
          _signOut(context, model),
        ],
      );
    }
    if (widget.path == '/invite') return _inviteForm(context, model);
    if (model.workspaceJustCreated &&
        model.organization != null &&
        (widget.path == '/signup' || widget.path == '/register-company')) {
      return (
        '가입 완료',
        '${model.organization!.name} 업무 공간을 이용할 수 있습니다.',
        [
          const _SignupSteps(current: 4),
          _primary('업무 공간 열기', () => context.go(workspaceAccountPath)),
        ],
      );
    }
    if (account?.available.isNotEmpty == true) {
      return (
        '업무 공간 선택',
        '지금 이용할 회사와 역할을 선택하세요.',
        [
          for (final entry in account!.available)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => model.openAccountWorkspace(entry),
                style: OutlinedButton.styleFrom(
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: Text('${entry.name} · ${entry.role.title}'),
              ),
            ),
          ..._pending(account),
          _error(context),
          _signOut(context, model),
        ],
      );
    }
    final hasPending =
        account?.workspaces.any((entry) => entry.pending) ?? false;
    if ((widget.path == '/register-company' || widget.path == '/signup') &&
        !hasPending) {
      return _companyForm(context, model);
    }
    return (
      hasPending ? '기업 소속 승인 대기' : '기업 소속 연결',
      hasPending
          ? '승인 후 해당 기업의 업무 공간을 이용할 수 있어요.'
          : '새 기업을 등록하거나 관리자에게 받은 초대로 합류하세요.',
      [
        if (account?.emailVerified == true) _notice('이메일 확인 완료'),
        ..._pending(account),
        _error(context),
        if (hasPending)
          _primary('승인 상태 다시 확인', () => model.refreshAccount())
        else
          _primary('새 기업 등록', () => context.go('/register-company')),
        TextButton(
          onPressed: _busy ? null : () => context.go('/invite'),
          child: const Text('초대받은 기업에 합류'),
        ),
        _signOut(context, model),
      ],
    );
  }

  (String, String, List<Widget>) _credentials(
    BuildContext context, {
    required bool signup,
  }) {
    final model = _model;
    final invite = widget.invite;
    final admin = widget.path == '/admin';
    final connected = model != null && !widget.preview && !widget.unavailable;
    final emailEnabled = connected && model.supportsEmailAuth;
    return (
      signup
          ? '리핏 계정 만들기'
          : admin
          ? '리핏 관리자 로그인'
          : '리핏에 로그인',
      signup
          ? '계정을 만들고 소속 기업을 연결하세요.'
          : admin
          ? '관리자 권한이 있는 Google 계정으로 로그인하세요.'
          : emailEnabled
          ? '이메일과 비밀번호로 리핏 업무 공간을 열어보세요.'
          : 'Google 계정으로 리핏 업무 공간을 열어보세요.',
      [
        if (signup) const _SignupSteps(current: 1),
        if (invite != null) _notice('계정 확인 후 받은 기업 초대로 돌아갑니다.'),
        if (!admin && emailEnabled)
          AutofillGroup(
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (signup) ...[
                    TextFormField(
                      controller: _name,
                      enabled: emailEnabled && !_busy,
                      autofillHints: const [AutofillHints.name],
                      textInputAction: TextInputAction.next,
                      maxLength: 80,
                      decoration: const InputDecoration(
                        labelText: '이름',
                        counterText: '',
                      ),
                      validator: (value) =>
                          (value ?? '').trim().isEmpty ? '이름을 입력하세요.' : null,
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextFormField(
                    controller: _email,
                    enabled: emailEnabled && !_busy,
                    autocorrect: false,
                    autofillHints: const [AutofillHints.email],
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(labelText: '이메일'),
                    validator: _emailError,
                  ),
                  const SizedBox(height: 12),
                  _PasswordInput(
                    controller: _password,
                    label: '비밀번호',
                    enabled: emailEnabled && !_busy,
                    signup: signup,
                    validator: (value) {
                      if (value == null || value.isEmpty) return '비밀번호를 입력하세요.';
                      if (signup && value.length < 6) {
                        return '비밀번호를 6자 이상 입력하세요.';
                      }
                      return null;
                    },
                    onSubmit: signup ? null : () => _submitEmail(model, signup),
                  ),
                  if (signup) ...[
                    const SizedBox(height: 12),
                    _PasswordInput(
                      controller: _passwordAgain,
                      label: '비밀번호 확인',
                      enabled: emailEnabled && !_busy,
                      signup: true,
                      validator: (value) =>
                          value != _password.text ? '비밀번호가 일치하지 않습니다.' : null,
                      onSubmit: () => _submitEmail(model, signup),
                    ),
                  ] else
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: emailEnabled && !_busy
                            ? () => showDialog<void>(
                                context: context,
                                builder: (_) => _PasswordResetDialog(
                                  model: model,
                                  email: _email.text.trim(),
                                ),
                              )
                            : null,
                        child: const Text('비밀번호 찾기'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (signup) ...[
          const SizedBox(height: 10),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: _deepTeal,
            title: const Text('필수 · 계정 정보 사용 확인'),
            subtitle: const Text('회사 소속과 초대 확인에 계정 식별 정보와 이메일 확인 상태를 사용합니다.'),
            value: _acknowledged,
            onChanged: _busy || !connected
                ? null
                : (checked) => setState(() => _acknowledged = checked == true),
          ),
          const SizedBox(height: 14),
        ],
        _error(context),
        if (widget.unavailable || widget.preview)
          _notice('현재 인증 서비스에 연결할 수 없습니다. 잠시 후 다시 시도하세요.'),
        if (!admin && emailEnabled)
          FilledButton(
            onPressed: emailEnabled && !_busy && (!signup || _acknowledged)
                ? () => _submitEmail(model, signup)
                : null,
            child: Text(
              _busy
                  ? '계정 확인 중'
                  : signup
                  ? '회원가입'
                  : '로그인',
            ),
          ),
        if (connected)
          (emailEnabled && !admin
              ? TextButton(
                  key: const ValueKey('existing-google-sign-in'),
                  onPressed: _busy || (signup && !_acknowledged)
                      ? null
                      : widget.onSignIn,
                  child: const Text('Google 계정으로 계속'),
                )
              : _primary(signup ? '회원가입' : '로그인', () {
                  if (!signup || _acknowledged) widget.onSignIn?.call();
                }, enabled: !signup || _acknowledged)),
        const SizedBox(height: 12),
        if (!admin)
          TextButton(
            onPressed: _busy
                ? null
                : () => context.go(
                    accessPath(signup ? '/login' : '/signup', invite),
                  ),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: signup ? '이미 계정이 있으신가요? ' : '리핏 회원이 아니신가요? ',
                    style: const TextStyle(fontWeight: FontWeight.w400),
                  ),
                  TextSpan(
                    text: signup ? '로그인' : '회원가입',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (widget.showAdmin && !signup && !admin && invite == null)
          _adminConsoleButton(context),
        if (!signup &&
            !admin &&
            invite == null &&
            widget.onOpenRolePreview != null)
          TextButton(
            onPressed: _busy ? null : widget.onOpenRolePreview,
            child: Text(widget.rolePreviewLabel!),
          ),
        ..._publicRolePreviews(),
        if (!signup && !admin && invite == null && widget.onOpenSample != null)
          TextButton(
            onPressed: _busy ? null : widget.onOpenSample,
            child: const Text('로그인 없이 샘플 체험'),
          ),
      ],
    );
  }

  List<Widget> _publicRolePreviews() {
    final open = widget.onPublicRolePreview;
    if (open == null) return const [];
    return [
      const Divider(height: 24, color: _border),
      const Text(
        '역할별 업무 화면 미리보기',
        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 4),
      const Text('공개·예시 자료로 두 역할의 메뉴를 둘러볼 수 있어요.'),
      const SizedBox(height: 12),
      for (final role in CompanyRole.values) ...[
        OutlinedButton(
          onPressed: _busy ? null : () => open(role),
          style:
              OutlinedButton.styleFrom(
                minimumSize: const Size(0, 54),
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 16,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                side: const BorderSide(color: _border),
                backgroundColor: const Color(0xFFF8FAFA),
                foregroundColor: _ink,
              ).copyWith(
                side: WidgetStateProperty.resolveWith(
                  (states) => BorderSide(
                    color: states.contains(WidgetState.focused)
                        ? _deepTeal
                        : _border,
                    width: states.contains(WidgetState.focused) ? 2 : 1,
                  ),
                ),
              ),
          child: Row(
            children: [
              Icon(
                role == CompanyRole.buyer
                    ? Icons.business_outlined
                    : Icons.inventory_2_outlined,
                size: 20,
                color: _deepTeal,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '${role.title} 미리보기',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Icon(
                Icons.arrow_forward_rounded,
                size: 18,
                color: _deepTeal,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
      ],
    ];
  }

  Future<void> _submitEmail(WorkspaceController? model, bool signup) async {
    if (model == null ||
        !model.supportsEmailAuth ||
        _busy ||
        (signup && !_acknowledged) ||
        _form.currentState?.validate() != true) {
      return;
    }
    final email = _email.text.trim();
    final success = signup
        ? await model.registerEmail(_name.text.trim(), email, _password.text)
        : await model.signInWithEmail(email, _password.text);
    if (mounted && (success || model.signedIn)) {
      _password.clear();
      _passwordAgain.clear();
      if (!signup && success) widget.onContinueAccount?.call();
    }
  }

  Widget _adminConsoleButton(BuildContext context) => TextButton.icon(
    onPressed: _busy ? null : () => context.go('/admin'),
    icon: const Icon(Icons.admin_panel_settings_outlined, size: 18),
    label: const Text('관리자 콘솔'),
  );

  (String, String, List<Widget>) _companyForm(
    BuildContext context,
    WorkspaceController model,
  ) {
    if (!_enteringCompany) {
      return (
        '기업 유형 선택',
        '등록할 새 기업에서 하려는 일을 선택하세요.',
        [
          const _SignupSteps(current: 2),
          RadioGroup<CompanyRole>(
            groupValue: _role,
            onChanged: (role) => setState(() => _role = role),
            child: Column(
              children: [
                for (final role in CompanyRole.values)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Material(
                      color: _role == role ? _mint : Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(
                          color: _role == role ? _deepTeal : _border,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: RadioListTile<CompanyRole>(
                        value: role,
                        enabled: !_busy,
                        title: Text(
                          role.title,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(role.registrationDescription),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _primary(
            '다음',
            () => setState(() => _enteringCompany = true),
            enabled: _role != null,
          ),
          TextButton(
            onPressed: _busy ? null : () => context.go('/invite'),
            child: const Text('초대받은 기업에 합류'),
          ),
          _signOut(context, model),
        ],
      );
    }
    return (
      '기업 정보 입력',
      '${_role!.title}으로 새 기업을 등록합니다.',
      [
        const _SignupSteps(current: 3),
        Form(
          key: _form,
          child: TextFormField(
            controller: _company,
            enabled: !_busy,
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: '회사명',
              counterText: '',
            ),
            validator: (value) =>
                (value ?? '').trim().length < 2 ? '회사명을 두 글자 이상 입력하세요.' : null,
          ),
        ),
        const SizedBox(height: 14),
        _error(context),
        _primary('기업 등록', () async {
          if (_form.currentState?.validate() != true) return;
          await model.createWorkspace(_company.text.trim(), _role!);
        }),
        TextButton(
          onPressed: _busy
              ? null
              : () => setState(() => _enteringCompany = false),
          child: const Text('기업 유형 다시 선택'),
        ),
      ],
    );
  }

  (String, String, List<Widget>) _inviteForm(
    BuildContext context,
    WorkspaceController model,
  ) {
    if (_acceptedInvitation) {
      return (
        '가입 완료',
        '초대에 지정된 권한으로 기업에 합류했습니다.',
        [
          const _SignupSteps(current: 4),
          _primary('업무 공간 열기', () => context.go(workspaceAccountPath)),
        ],
      );
    }
    final checked = _checkedInvite;
    return (
      '초대받은 기업에 합류',
      '관리자에게 받은 초대를 확인하고 부여된 권한으로 합류하세요.',
      [
        Form(
          key: _form,
          child: TextFormField(
            controller: _code,
            enabled: !_busy,
            textCapitalization: TextCapitalization.characters,
            maxLength: 24,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              counterText: '',
              labelText: '초대 코드',
            ),
            validator: (value) => (value ?? '').trim().length < 2
                ? '관리자에게 받은 초대 코드를 입력하세요.'
                : null,
            onChanged: (_) {
              if (_checkedInvite != null) setState(() => _checkedInvite = null);
            },
          ),
        ),
        const SizedBox(height: 12),
        if (checked != null) ...[
          _notice(
            '${checked.ticket.name} · ${checked.ticket.role.title}\n구성원 권한으로 합류합니다.',
          ),
        ],
        _error(context),
        _primary(checked == null ? '초대 확인' : '초대 수락', () async {
          if (_form.currentState?.validate() != true) return;
          final code = _code.text.trim();
          if (checked != null && checked.code == code) {
            final joined = await model.joinWorkspace(code);
            if (joined && mounted) setState(() => _acceptedInvitation = true);
          } else {
            final ticket = await model.inspectInvite(code);
            if (mounted && ticket != null) {
              setState(() => _checkedInvite = (code: code, ticket: ticket));
            }
          }
        }),
        _back(context),
      ],
    );
  }

  List<Widget> _pending(WorkspaceAccount? account) => [
    for (final entry in account?.workspaces ?? const <AccountWorkspace>[])
      if (entry.pending) _notice('${entry.name} · ${entry.role.title}\n승인 대기'),
  ];

  Widget _primary(String text, VoidCallback action, {bool enabled = true}) =>
      FilledButton(
        onPressed: _busy || !enabled ? null : action,
        child: Text(text),
      );

  Widget _back(BuildContext context) => TextButton(
    onPressed: _busy ? null : () => context.go(workspaceAccountPath),
    child: const Text('계정 화면으로 돌아가기'),
  );

  Widget _signOut(BuildContext context, WorkspaceController model) =>
      TextButton(
        onPressed: _busy ? null : () => model.signOut(),
        child: const Text('다른 계정으로 로그인'),
      );

  Widget _error(BuildContext context) {
    final error = _model?.error;
    if (error == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        liveRegion: true,
        child: Text(
          error,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ),
    );
  }

  Widget _notice(String text) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: _mint,
      border: Border.all(color: _border),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(text),
  );
}
