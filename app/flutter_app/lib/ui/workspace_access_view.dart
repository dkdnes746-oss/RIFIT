import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/platform_admin.dart';
import '../data/workspace_account.dart';
import 'admin_login_form.dart';
import 'vendor_bids_view.dart' show vendorBidsPath;
import 'workspace_controller.dart';

const _navy = Color(0xFF17365D);
const _text = Color(0xFF334155);
const _border = Color(0xFFDCE5F0);
const _mist = Color(0xFFF4F7FB);
const _ivory = Color(0xFFF7F5EF);
const _forest = Color(0xFF173F33);
const _ink = Color(0xFF23372E);
const _quietGreen = Color(0xFF46594E);
const _formLine = Color(0xFFD6DCD1);
const _sage = Color(0xFFE6EDE3);

extension RoleLabel on CompanyRole {
  String get title => this == CompanyRole.buyer ? '사용기업' : '공급기업';
  String get registrationDescription => switch (this) {
    CompanyRole.buyer => '아웃소싱 업체를 찾고 발주합니다.',
    CompanyRole.vendor => '입찰 공고를 찾고 제안서를 준비합니다.',
  };
}

String accessPath(String path, String? invite) => Uri(
  path: path,
  queryParameters: invite == null ? null : {'invite': invite},
).toString();

class WorkspaceAccessView extends StatefulWidget {
  const WorkspaceAccessView({
    super.key,
    required this.path,
    required this.invite,
    required this.appBar,
    required this.model,
    required this.preview,
    required this.unavailable,
    required this.onHome,
    required this.onSignIn,
    required this.onLocalRoleSignIn,
    this.publicRolePreview = false,
    this.publicSourceData = false,
    this.privateBidEntry = false,
    this.showAdmin = true,
    this.googleLoginPath = '/login?method=google',
    required this.onOpenSample,
    required this.onSample,
  });

  final String path;
  final String? invite;
  final PreferredSizeWidget appBar;
  final WorkspaceController? model;
  final bool preview;
  final bool unavailable;
  final VoidCallback onHome;
  final VoidCallback? onSignIn;
  final ValueChanged<CompanyRole>? onLocalRoleSignIn;
  final bool publicRolePreview;
  final bool publicSourceData;
  final bool privateBidEntry;
  final bool showAdmin;
  final String googleLoginPath;
  final VoidCallback? onOpenSample;
  final ValueChanged<CompanyRole> onSample;

  @override
  State<WorkspaceAccessView> createState() => _WorkspaceAccessViewState();
}

class _WorkspaceAccessViewState extends State<WorkspaceAccessView> {
  final _form = GlobalKey<FormState>();
  final _company = TextEditingController();
  late final _code = TextEditingController(text: widget.invite);
  ({String code, WorkspaceInvite ticket})? _checkedInvite;
  CompanyRole? _role;
  bool _acknowledged = false;

  WorkspaceController? get _model => widget.model;
  bool get _busy => _model?.busy == true;
  String _companyAccessPath(String path) =>
      widget.privateBidEntry ? '$path?from=private-bids' : path;
  String get _companyAccessReturn =>
      widget.privateBidEntry ? '$vendorBidsPath?tab=private' : '/login';

  @override
  void dispose() {
    _company.dispose();
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final localRole = !widget.preview && !widget.unavailable
        ? widget.onLocalRoleSignIn
        : null;
    final chooseRole =
        localRole ?? (widget.publicRolePreview ? widget.onSample : null);
    if (chooseRole != null) {
      final publicPreview = localRole == null;
      return _CredentialPage(
        title: publicPreview ? '리핏에 로그인' : '리핏 테스트 로그인',
        description: publicPreview
            ? (widget.publicSourceData
                  ? '가입 없이 역할을 선택해 OpenDART 공시와 나라장터 공개 공고를 확인하세요. 민간 공고는 공급기업 계정으로 로그인하면 볼 수 있습니다.'
                  : '가입 없이 역할을 선택해 둘러보세요. 체험 화면에는 예시 데이터가 표시됩니다.')
            : '회원가입 없이 접속할 역할을 선택하세요.',
        onHome: widget.onHome,
        content: [
          _error(context),
          FilledButton.icon(
            onPressed: _busy ? null : () => chooseRole(CompanyRole.buyer),
            icon: const Icon(Icons.business_outlined),
            label: const Text('사용기업 로그인'),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _busy ? null : () => chooseRole(CompanyRole.vendor),
            icon: const Icon(Icons.inventory_2_outlined),
            label: const Text('공급기업 로그인'),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: _busy ? null : () => context.go(widget.googleLoginPath),
            child: const Text('Google로 로그인'),
          ),
          if (publicPreview)
            TextButton(
              onPressed: () => context.go('/signup'),
              child: const Text('회원가입'),
            ),
          if (widget.showAdmin) _adminConsoleButton(context),
          if (_busy)
            Semantics(liveRegion: true, child: const Text('테스트 계정 확인 중')),
          if (!publicPreview && widget.onOpenSample != null)
            TextButton(
              onPressed: _busy ? null : widget.onOpenSample,
              child: const Text('로그인 없이 샘플 체험'),
            ),
        ],
      );
    }
    final (title, description, content) = _contents(context);
    final admin = widget.path == '/admin';
    if (admin || (_model?.signedIn != true && widget.path != '/sample')) {
      return _CredentialPage(
        title: title,
        description: description,
        onHome: widget.onHome,
        content: content,
        beforeTitle:
            widget.showAdmin &&
                (admin || (widget.path == '/login' && widget.invite == null))
            ? SegmentedButton<bool>(
                showSelectedIcon: false,
                expandedInsets: EdgeInsets.zero,
                segments: const [
                  ButtonSegment(value: false, label: Text('일반 로그인')),
                  ButtonSegment(value: true, label: Text('관리자 로그인')),
                ],
                selected: {admin},
                onSelectionChanged: _busy
                    ? null
                    : (selection) =>
                          context.go(selection.single ? '/admin' : '/login'),
              )
            : null,
      );
    }
    return Scaffold(
      appBar: widget.appBar,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 600;
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(20, wide ? 58 : 25, 20, 30),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 476),
                  child: Material(
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: const BorderSide(color: _border),
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(wide ? 32 : 20),
                      child: DefaultTextStyle.merge(
                        style: const TextStyle(
                          fontFamily: 'Pretendard',
                          color: _text,
                          fontSize: 15,
                          height: 1.48,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Semantics(
                              header: true,
                              child: Text(
                                title,
                                style: TextStyle(
                                  fontSize: wide ? 32 : 28,
                                  color: _navy,
                                  height: 1.22,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(height: 9),
                            Text(description),
                            const SizedBox(height: 24),
                            ...content,
                            if (widget.model?.signedIn == true &&
                                widget.showAdmin &&
                                widget.model?.account?.platformAdmin == true)
                              TextButton.icon(
                                onPressed: () => context.go('/admin'),
                                icon: const Icon(
                                  Icons.admin_panel_settings_outlined,
                                ),
                                label: const Text('관리자 콘솔'),
                              ),
                            const SizedBox(height: 16),
                            const Divider(height: 1, color: _border),
                            const SizedBox(height: 4),
                            TextButton(
                              onPressed: widget.onHome,
                              child: const Text('리핏 온보딩으로 돌아가기'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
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
            _credentialNote(adminLoginError),
            if (model!.accountLoadFailed)
              FilledButton(
                onPressed: _busy ? null : () => model.refreshAccount(),
                child: const Text('관리자 권한 다시 확인'),
              ),
            _signOut(context, model),
          ] else if (widget.unavailable ||
              widget.preview ||
              model?.repository is! AdminCredentialsRepository)
            _credentialNote('현재 관리자 인증을 사용할 수 없습니다.')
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
        'Google 계정의 이메일을 확인한 뒤 기업을 등록하거나 초대를 수락할 수 있어요.',
        [
          _notice('확인된 이메일이 필요합니다. 기존 Google 계정의 이메일 확인 상태를 점검해 주세요.'),
          _error(context),
          _primary('이메일 상태 다시 확인', () => model.refreshAccount()),
          _signOut(context, model),
        ],
      );
    }
    if (widget.path == '/invite') return _inviteForm(context, model);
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
    if (widget.path == '/register-company' && !hasPending) {
      return _companyForm(context, model);
    }
    return (
      hasPending ? '기업 소속 승인 대기' : '기업 소속 연결',
      hasPending
          ? '승인 후 해당 기업의 업무 공간을 이용할 수 있어요.'
          : widget.privateBidEntry
          ? '민간 공고를 보려면 공급기업 소속을 연결하세요. 공급기업을 등록하거나 기존 기업의 초대로 합류하면 구독 없이 열람할 수 있습니다.'
          : '새 기업을 등록하거나 관리자에게 받은 초대로 합류하세요.',
      [
        if (account?.emailVerified == true) _notice('Google 이메일 확인 완료'),
        ..._pending(account),
        _error(context),
        if (hasPending)
          _primary('승인 상태 다시 확인', () => model.refreshAccount())
        else
          _primary(
            '새 기업 등록',
            () => context.go(_companyAccessPath('/register-company')),
          ),
        TextButton(
          onPressed: _busy
              ? null
              : () => context.go(_companyAccessPath('/invite')),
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
    final connected = model != null && !widget.preview && !widget.unavailable;
    final localLogin = !signup && invite == null && connected
        ? widget.onLocalRoleSignIn
        : null;
    return (
      signup ? '리핏 계정 만들기' : '리핏에 로그인',
      signup
          ? 'Google 계정을 확인한 뒤\n기업을 등록하거나 받은 초대를 수락하세요.'
          : widget.privateBidEntry
          ? '민간 공고는 공급기업 소속 계정으로 로그인하면 구독 없이 볼 수 있습니다.'
          : 'Google 계정으로 리핏 업무를 시작하세요.',
      [
        if (invite != null) _credentialNote('계정 확인 후 받은 기업 초대로 돌아갑니다.'),
        if (signup) ...[
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: _forest,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            title: const Text(
              '필수 · Google 계정 정보 사용 확인',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              '회사 소속과 초대 확인에 Google 계정 식별 정보와 이메일 확인 상태를 사용합니다.',
              style: TextStyle(fontSize: 14, height: 1.5, color: _quietGreen),
            ),
            value: _acknowledged,
            onChanged: _busy
                ? null
                : (checked) => setState(() => _acknowledged = checked == true),
          ),
          const SizedBox(height: 10),
          const Text(
            '선택 동의 · 현재 수집 항목 없음',
            style: TextStyle(fontSize: 14, color: _quietGreen),
          ),
          const SizedBox(height: 24),
        ],
        if (widget.unavailable)
          _credentialNote('현재 Google 인증에 연결할 수 없습니다. 잠시 후 다시 시도하세요.')
        else ...[
          if (!widget.preview) _error(context),
          if (localLogin != null) ...[
            SegmentedButton<CompanyRole>(
              emptySelectionAllowed: true,
              showSelectedIcon: false,
              expandedInsets: EdgeInsets.zero,
              segments: [
                for (final role in CompanyRole.values)
                  ButtonSegment(value: role, label: Text('${role.title} 로그인')),
              ],
              selected: const {},
              onSelectionChanged: _busy
                  ? null
                  : (selection) {
                      if (selection.isNotEmpty) localLogin(selection.single);
                    },
            ),
            const SizedBox(height: 12),
          ],
          FilledButton.icon(
            onPressed: connected && !_busy && (!signup || _acknowledged)
                ? widget.onSignIn
                : null,
            icon: const Icon(Icons.login, size: 19),
            label: Text(
              _busy
                  ? '계정 확인 중'
                  : signup
                  ? '회원가입'
                  : '로그인',
            ),
          ),
          if (widget.preview) ...[
            const SizedBox(height: 12),
            _credentialNote('승인용 미리보기\nGoogle 인증·기업 등록은 실행되지 않습니다.'),
          ],
        ],
        const SizedBox(height: 12),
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
                  text: signup ? '이미 계정이 있으신가요? ' : '계정이 없으신가요? ',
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
        if (widget.showAdmin && !signup && invite == null)
          _adminConsoleButton(context),
        if (!signup && invite == null && widget.onOpenSample != null)
          TextButton(
            onPressed: _busy ? null : widget.onOpenSample,
            child: const Text('로그인 없이 샘플 체험'),
          ),
      ],
    );
  }

  Widget _adminConsoleButton(BuildContext context) => TextButton.icon(
    onPressed: _busy ? null : () => context.go('/admin'),
    icon: const Icon(Icons.admin_panel_settings_outlined, size: 18),
    label: const Text('관리자 콘솔'),
  );

  Widget _credentialNote(String message) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
    decoration: BoxDecoration(
      color: _sage,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(message, style: const TextStyle(color: _forest, fontSize: 14)),
  );

  (String, String, List<Widget>) _companyForm(
    BuildContext context,
    WorkspaceController model,
  ) => (
    '새 기업 등록',
    '기업명과 리핏에서 수행할 업무를 선택하세요.',
    [
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _company,
              enabled: !_busy,
              maxLength: 80,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: '회사명',
                counterText: '',
              ),
              validator: (value) => (value ?? '').trim().length < 2
                  ? '회사명을 두 글자 이상 입력하세요.'
                  : null,
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<CompanyRole>(
              initialValue: _role,
              isExpanded: true,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: '기업 역할',
              ),
              items: [
                for (final role in CompanyRole.values)
                  DropdownMenuItem(value: role, child: Text(role.title)),
              ],
              onChanged: _busy ? null : (role) => setState(() => _role = role),
              validator: (role) => role == null ? '기업 역할을 선택하세요.' : null,
            ),
            const SizedBox(height: 10),
            for (final role in CompanyRole.values)
              Text('${role.title} · ${role.registrationDescription}'),
          ],
        ),
      ),
      const SizedBox(height: 14),
      _error(context),
      _primary('기업 등록', () async {
        if (_form.currentState?.validate() != true) return;
        final registered = await model.createWorkspace(
          _company.text.trim(),
          _role!,
        );
        if (registered && context.mounted) context.go(_companyAccessReturn);
      }),
      _back(context),
    ],
  );

  (String, String, List<Widget>) _inviteForm(
    BuildContext context,
    WorkspaceController model,
  ) {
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
            if (joined && context.mounted) context.go(_companyAccessReturn);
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

  Widget _primary(String text, VoidCallback action) =>
      FilledButton(onPressed: _busy ? null : action, child: Text(text));

  Widget _back(BuildContext context) => TextButton(
    onPressed: _busy ? null : () => context.go('/login'),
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
      color: _mist,
      border: Border.all(color: _border),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(text),
  );
}

class _CredentialPage extends StatelessWidget {
  const _CredentialPage({
    required this.title,
    required this.description,
    required this.onHome,
    required this.content,
    this.beforeTitle,
  });

  final String title;
  final String description;
  final VoidCallback onHome;
  final List<Widget> content;
  final Widget? beforeTitle;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    return Theme(
      data: base.copyWith(
        textTheme: base.textTheme.apply(
          fontFamily: 'Pretendard',
          bodyColor: _ink,
          displayColor: _ink,
        ),
        focusColor: const Color(0x33457B63),
      ),
      child: Scaffold(
        backgroundColor: _ivory,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final split = constraints.maxWidth >= 1024;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SafeArea(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(24, split ? 44 : 23, 24, 28),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 400),
                          child: DefaultTextStyle.merge(
                            style: const TextStyle(
                              fontFamily: 'Pretendard',
                              color: _ink,
                              fontSize: 15,
                              height: 1.5,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton(
                                    style: _linkStyle,
                                    onPressed: onHome,
                                    child: Image.asset(
                                      'assets/brand/rifit-lockup.png',
                                      width: 119,
                                      semanticLabel: '리핏 홈',
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  height: beforeTitle == null
                                      ? (split ? 78 : 42)
                                      : 32,
                                ),
                                if (beforeTitle != null) ...[
                                  beforeTitle!,
                                  const SizedBox(height: 24),
                                ],
                                Semantics(
                                  header: true,
                                  child: Text(
                                    title,
                                    style: const TextStyle(
                                      color: _ink,
                                      fontSize: 32,
                                      height: 1.22,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  description,
                                  style: const TextStyle(color: _quietGreen),
                                ),
                                const SizedBox(height: 28),
                                FilledButtonTheme(
                                  data: FilledButtonThemeData(
                                    style: _primaryStyle,
                                  ),
                                  child: TextButtonTheme(
                                    data: TextButtonThemeData(
                                      style: _linkStyle,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: content,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                const Divider(height: 1, color: _formLine),
                                const SizedBox(height: 4),
                                TextButton(
                                  style: _linkStyle,
                                  onPressed: onHome,
                                  child: const Text('리핏 온보딩으로 돌아가기'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (split) const Expanded(child: _ComparisonPanel()),
              ],
            );
          },
        ),
      ),
    );
  }

  static final _primaryStyle =
      FilledButton.styleFrom(
        backgroundColor: _forest,
        foregroundColor: Colors.white,
        disabledBackgroundColor: const Color(0xFF506E60),
        disabledForegroundColor: Colors.white,
        minimumSize: const Size(0, 50),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ).copyWith(
        visualDensity: VisualDensity.standard,
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? const BorderSide(color: Color(0xFFB4DDC7), width: 2)
              : null,
        ),
      );

  static final _linkStyle =
      TextButton.styleFrom(
        foregroundColor: _forest,
        alignment: Alignment.centerLeft,
        minimumSize: const Size(44, 48),
        padding: const EdgeInsets.symmetric(vertical: 9),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        textStyle: const TextStyle(
          fontFamily: 'Pretendard',
          fontSize: 15,
          fontWeight: FontWeight.w600,
          height: 1.45,
        ),
      ).copyWith(
        visualDensity: VisualDensity.standard,
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? const BorderSide(color: _forest, width: 2)
              : null,
        ),
      );
}

class _ComparisonPanel extends StatelessWidget {
  const _ComparisonPanel();

  static const _metrics = [
    ('매출', '742억 원', '588억 원'),
    ('영업이익', '29.7억 원', '33.5억 원'),
    ('물류 매출 비중', '60%', '70%'),
  ];

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _forest,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            const insets = EdgeInsets.symmetric(horizontal: 42, vertical: 48);
            return SingleChildScrollView(
              padding: insets,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - insets.vertical)
                      .clamp(0.0, double.infinity)
                      .toDouble(),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 492),
                    child: DefaultTextStyle.merge(
                      style: const TextStyle(
                        fontFamily: 'Pretendard',
                        color: _ink,
                        fontSize: 15,
                        height: 1.45,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '업체는 데이터로 비교하고,\n입찰은 기록으로 이어가세요.',
                            style: TextStyle(
                              color: _ivory,
                              fontSize: constraints.maxWidth < 600 ? 32 : 39,
                              height: 1.28,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 30),
                          _comparisonCard(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _comparisonCard() => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xFFFCFBF7),
      borderRadius: BorderRadius.circular(14),
      boxShadow: const [
        BoxShadow(
          color: Color(0x2213231D),
          blurRadius: 20,
          offset: Offset(0, 8),
        ),
      ],
    ),
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                child: const Text(
                  'BPO 기업 비교',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: _forest,
                  ),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: _sage,
                  borderRadius: BorderRadius.circular(5),
                ),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Text(
                    '예시 데이터',
                    style: TextStyle(
                      color: _forest,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 17),
          Table(
            border: const TableBorder(
              horizontalInside: BorderSide(color: _formLine),
            ),
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            columnWidths: const {0: FlexColumnWidth(1.17)},
            children: [
              TableRow(
                decoration: const BoxDecoration(color: _sage),
                children: [
                  _cell('비교 항목', header: true),
                  _cell('샘플 물류 A', numeric: true, header: true),
                  _cell('샘플 물류 B', numeric: true, header: true),
                ],
              ),
              for (final (label, left, right) in _metrics)
                TableRow(
                  children: [
                    _cell(label),
                    _cell(left, numeric: true),
                    _cell(right, numeric: true),
                  ],
                ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _cell(String text, {bool numeric = false, bool header = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 11),
        child: Text(
          text,
          textAlign: numeric ? TextAlign.right : TextAlign.left,
          style: TextStyle(
            color: header || numeric ? _forest : _quietGreen,
            fontSize: 14,
            fontWeight: header || numeric ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      );
}
