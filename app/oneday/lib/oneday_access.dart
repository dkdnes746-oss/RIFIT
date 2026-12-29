import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import 'oneday_account.dart';
import 'oneday_theme.dart';

enum _AccessStep { welcome, login, role, register }

class OnedayAccess extends StatefulWidget {
  const OnedayAccess({
    super.key,
    required this.connect,
    required this.buildHome,
  });

  final Future<OnedayAccountGateway> Function() connect;
  final Widget Function(OnedayAccount account, VoidCallback signOut) buildHome;

  @override
  State<OnedayAccess> createState() => _OnedayAccessState();
}

class _OnedayAccessState extends State<OnedayAccess> {
  final _loginForm = GlobalKey<FormState>();
  final _registerForm = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  OnedayAccountGateway? _connected;
  OnedayAccount? _account;
  OnedayRole? _role;
  _AccessStep _step = _AccessStep.welcome;
  String? _error;
  bool _obscure = true;
  bool _busy = false;
  bool _restoring = true;

  bool get _working => _busy || _restoring;
  GlobalKey<FormState> get _form =>
      _step == _AccessStep.register ? _registerForm : _loginForm;

  @override
  void initState() {
    super.initState();
    unawaited(_restore());
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<OnedayAccountGateway> _gateway() async =>
      _connected ??= await widget.connect();

  Future<void> _restore() async {
    try {
      final account = await (await _gateway()).restore();
      if (mounted && account != null) _showAccount(account);
    } catch (_) {
      if (mounted) {
        setState(() => _error = '테스트 인증 서버에 연결하지 못했어요. 로그인 화면에서 다시 시도해 주세요.');
      }
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  Future<void> _perform(
    Future<void> Function(OnedayAccountGateway) action, {
    required String fallback,
  }) async {
    if (_working) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      await action(await _gateway());
    } catch (error) {
      if (!mounted) return;
      final message = switch (error) {
        FirebaseException(
          code: 'invalid-credential' ||
              'invalid-login-credentials' ||
              'wrong-password' ||
              'user-not-found',
        ) =>
          '이메일 또는 비밀번호를 확인해 주세요.',
        FirebaseException(code: 'email-already-in-use') =>
          '이미 가입된 이메일이에요. 로그인해 주세요.',
        FirebaseException(code: 'weak-password') => '비밀번호를 6자 이상 입력해 주세요.',
        FirebaseException(code: 'too-many-requests') =>
          '시도가 너무 많아요. 잠시 후 다시 시도해 주세요.',
        FirebaseException(code: 'network-request-failed' || 'unavailable') =>
          '연결 상태를 확인하고 다시 시도해 주세요.',
        _ => fallback,
      };
      if (_account?.role != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      } else {
        setState(() => _error = message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showAccount(OnedayAccount account) {
    _password.clear();
    setState(() {
      _account = account;
      if (account.role == null) _step = _AccessStep.role;
    });
  }

  void _navigate(_AccessStep step) {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    if (step == _AccessStep.welcome || step == _AccessStep.login) {
      _password.clear();
    }
    setState(() {
      _step = step;
      _error = null;
      _obscure = true;
    });
  }

  void _goBack() {
    if (_busy) return;
    if (_account != null) {
      _signOut();
    } else {
      _navigate(
        _step == _AccessStep.register ? _AccessStep.role : _AccessStep.welcome,
      );
    }
  }

  Future<void> _submit() async {
    if (_working || _form.currentState?.validate() != true) return;
    final email = _email.text.trim();
    final password = _password.text;
    final role = _role;
    final registering = _step == _AccessStep.register;

    await _perform(
      (gateway) async {
        if (!registering) {
          final account = await gateway.signIn(email, password);
          if (mounted) _showAccount(account);
          return;
        }
        if (role == null) return;
        final account = await gateway.register(email, password);
        if (!mounted) return;
        _showAccount(account);
        final completed = await gateway.chooseRole(role);
        if (mounted) _showAccount(completed);
      },
      fallback: registering
          ? '회원가입을 완료하지 못했어요. 다시 시도해 주세요.'
          : '로그인에 실패했어요. 다시 시도해 주세요.',
    );
  }

  void _continueWithRole() {
    final role = _role;
    if (role == null || _working) return;
    if (_account == null) {
      _navigate(_AccessStep.register);
      return;
    }
    unawaited(
      _perform((gateway) async {
        final account = await gateway.chooseRole(role);
        if (mounted) _showAccount(account);
      }, fallback: '회원 유형을 저장하지 못했어요. 다시 시도해 주세요.'),
    );
  }

  void _signOut() {
    unawaited(
      _perform((gateway) async {
        await gateway.signOut();
        if (!mounted) return;
        _email.clear();
        _password.clear();
        setState(() {
          _account = null;
          _role = null;
          _step = _AccessStep.login;
          _obscure = true;
        });
      }, fallback: '로그아웃하지 못했어요. 다시 시도해 주세요.'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeAccount = _account;
    if (activeAccount?.role != null) {
      return widget.buildHome(activeAccount!, _signOut);
    }

    return PopScope(
      canPop: _step == _AccessStep.welcome,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && _step != _AccessStep.welcome) _goBack();
      },
      child: Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              final wide = box.maxWidth >= 900;
              return SingleChildScrollView(
                key: ValueKey(_step),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                  wide ? 40 : 22,
                  10,
                  wide ? 40 : 22,
                  24,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 1120 : 480),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _AccessHeader(
                          showBack: _step != _AccessStep.welcome,
                          onBack: _step == _AccessStep.welcome || _busy
                              ? null
                              : _goBack,
                        ),
                        SizedBox(height: wide ? 48 : 24),
                        if (wide)
                          Row(
                            children: [
                              Expanded(
                                flex: 5,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 440,
                                    ),
                                    child: _content(wide: true),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 48),
                              const Expanded(
                                flex: 6,
                                child: _WelcomePhoto(height: 535),
                              ),
                            ],
                          )
                        else
                          _content(wide: false),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _content({required bool wide}) => switch (_step) {
    _AccessStep.welcome => _welcome(wide),
    _AccessStep.role => _rolePage(),
    _AccessStep.login || _AccessStep.register => _credentials(),
  };

  Widget _welcome(bool wide) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _AccessHeading('가까운 알바,\n내 시간에 맞게.', size: wide ? 61 : 44),
      const SizedBox(height: 13),
      const Text(
        '동네에서 비는 시간에 일하고,\n사람이 필요한 날엔 가까운 구직자를 만나세요.',
        style: _accessBody,
      ),
      if (!wide) ...[
        const SizedBox(height: 23),
        const _WelcomePhoto(height: 232),
      ],
      SizedBox(height: wide ? 32 : 24),
      _AccessError(_error),
      _AccessButton(text: '시작하기', onPressed: () => _navigate(_AccessStep.role)),
      const SizedBox(height: 6),
      TextButton(
        key: const Key('open-login'),
        onPressed: () => _navigate(_AccessStep.login),
        child: const Text('이미 계정이 있어요 · 로그인'),
      ),
    ],
  );

  Widget _rolePage() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _AccessHeading('어떻게 이용하시나요?'),
      const SizedBox(height: 10),
      Text(
        _account == null
            ? '가입할 때 사용할 유형을 하나 선택해 주세요.'
            : '이 계정으로 사용할 유형을 선택하면 가입이 완료돼요.',
        style: _accessBody,
      ),
      const SizedBox(height: 25),
      for (final role in OnedayRole.values) ...[
        _RoleOption(
          role: role,
          selected: role == _role,
          onPressed: _busy
              ? null
              : () => setState(() {
                  _role = role;
                  _error = null;
                }),
        ),
        const SizedBox(height: 12),
      ],
      const SizedBox(height: 12),
      _AccessError(_error),
      _AccessButton(
        text: _account == null ? '다음' : '가입 완료',
        busy: _busy,
        onPressed: _role == null || _working ? null : _continueWithRole,
      ),
    ],
  );

  Widget _credentials() {
    final registering = _step == _AccessStep.register;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _AccessHeading(
          registering ? '$onedayAppName 회원가입' : '$onedayAppName에 로그인',
        ),
        const SizedBox(height: 10),
        if (registering)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _busy ? null : _goBack,
              icon: Icon(
                _role == OnedayRole.employer
                    ? Icons.storefront_outlined
                    : Icons.person_outline_rounded,
                size: 18,
              ),
              label: Text('${_role?.label ?? ''} · 유형 변경'),
            ),
          ),
        const Text('테스트 계정의 이메일과 비밀번호를 입력해 주세요.', style: _accessBody),
        const SizedBox(height: 22),
        AutofillGroup(
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  key: const Key('account-email'),
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.next,
                  autocorrect: false,
                  enabled: !_busy,
                  decoration: const InputDecoration(
                    labelText: '이메일',
                    hintText: '예: worker@oneday.test',
                    prefixIcon: Icon(Icons.mail_outline_rounded, size: 19),
                  ),
                  validator: (value) =>
                      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                          .hasMatch(value?.trim() ?? '')
                      ? null
                      : '이메일 형식을 확인해 주세요.',
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('account-password'),
                  controller: _password,
                  obscureText: _obscure,
                  keyboardType: TextInputType.visiblePassword,
                  autofillHints: [
                    registering
                        ? AutofillHints.newPassword
                        : AutofillHints.password,
                  ],
                  textInputAction: TextInputAction.done,
                  enableSuggestions: false,
                  autocorrect: false,
                  enabled: !_busy,
                  onFieldSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    labelText: '비밀번호',
                    hintText: registering ? '6자 이상 입력' : '비밀번호 입력',
                    prefixIcon: const Icon(
                      Icons.lock_outline_rounded,
                      size: 19,
                    ),
                    suffixIcon: IconButton(
                      tooltip: _obscure ? '비밀번호 표시' : '비밀번호 숨기기',
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: Icon(
                        _obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 19,
                      ),
                    ),
                  ),
                  validator: (value) => switch (value?.length ?? 0) {
                    0 => '비밀번호를 입력해 주세요.',
                    < 6 when registering => '비밀번호를 6자 이상 입력해 주세요.',
                    _ => null,
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 22),
        _AccessError(_error),
        _AccessButton(
          text: registering ? '회원가입' : '로그인',
          busy: _working,
          onPressed: _working ? null : _submit,
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: _busy
              ? null
              : () => _navigate(
                  registering ? _AccessStep.login : _AccessStep.role,
                ),
          child: Text(registering ? '이미 계정이 있어요 · 로그인' : '처음이신가요? 회원가입'),
        ),
      ],
    );
  }
}

const _accessBody = TextStyle(color: mutedColor, fontSize: 15, height: 1.52);

class _AccessHeader extends StatelessWidget {
  const _AccessHeader({required this.showBack, required this.onBack});
  final bool showBack;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (showBack) ...[
        IconButton(
          tooltip: '뒤로',
          onPressed: onBack,
          icon: const Icon(Icons.arrow_back_rounded, size: 21),
          style: IconButton.styleFrom(backgroundColor: paperColor),
        ),
        const SizedBox(width: 7),
      ],
      Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: brandColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.bolt_rounded, color: paperColor, size: 25),
      ),
      const SizedBox(width: 9),
      Expanded(
        child: Text(
          onedayAppName,
          style: sectionTitleStyle.copyWith(fontSize: 20),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      const Tag(
        '테스트 모드',
        color: mintTint,
        foreground: mintInk,
        icon: Icons.science_outlined,
      ),
    ],
  );
}

class _AccessHeading extends StatelessWidget {
  const _AccessHeading(this.text, {this.size = 34});
  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: pageTitleStyle.copyWith(
        fontSize: size,
        height: 1.12,
        letterSpacing: -size * .038,
      ),
    ),
  );
}

class _WelcomePhoto extends StatelessWidget {
  const _WelcomePhoto({required this.height});
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(22),
    child: SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(
            color: inkColor,
            child: Image.asset(
              'assets/images/oneday-welcome.webp',
              fit: BoxFit.cover,
              alignment: const Alignment(.35, 0),
              excludeFromSemantics: true,
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [
                  Colors.black.withValues(alpha: .43),
                  Colors.transparent,
                ],
                stops: const [0, .54],
              ),
            ),
          ),
          Positioned(
            left: 15,
            right: 15,
            bottom: 15,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Container(
                padding: const EdgeInsets.fromLTRB(11, 9, 14, 9),
                decoration: BoxDecoration(
                  color: paperColor,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: brandColor,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.location_on_outlined,
                        color: paperColor,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('홍대·합정', style: smallLabelStyle),
                          Text(
                            '지도에서 동네 알바 찾기',
                            style: TextStyle(
                              color: inkColor,
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _AccessButton extends StatelessWidget {
  const _AccessButton({required this.text, this.onPressed, this.busy = false});
  final String text;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) => FilledButton(
    key: const Key('account-primary'),
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(54),
      textStyle: const TextStyle(
        fontFamily: 'Pretendard',
        fontSize: 16,
        fontWeight: FontWeight.w800,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    child: busy
        ? const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 10),
              Text('처리 중'),
            ],
          )
        : Text(text),
  );
}

class _AccessError extends StatelessWidget {
  const _AccessError(this.message);
  final String? message;

  @override
  Widget build(BuildContext context) {
    final current = message;
    if (current == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        liveRegion: true,
        child: Text(
          current,
          style: TextStyle(
            color: Theme.of(context).colorScheme.error,
            fontSize: 14,
          ),
        ),
      ),
    );
  }
}

class _RoleOption extends StatelessWidget {
  const _RoleOption({
    required this.role,
    required this.selected,
    this.onPressed,
  });

  final OnedayRole role;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final employer = role == OnedayRole.employer;
    final details = employer ? '공고를 올리고 지원자를 관리해요.' : '근처 단기알바를 찾고 지원해요.';
    const radius = BorderRadius.all(Radius.circular(18));

    return Semantics(
      key: ValueKey('role-${role.name}'),
      checked: selected,
      inMutuallyExclusiveGroup: true,
      enabled: onPressed != null,
      label: '${role.label}, $details',
      onTap: onPressed,
      excludeSemantics: true,
      child: Material(
        color: selected ? brandTint : paperColor,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: selected ? brandBorder : lineColor,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          onTap: onPressed,
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Row(
              children: [
                Container(
                  width: 45,
                  height: 45,
                  decoration: BoxDecoration(
                    color: selected ? brandColor : quietColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    employer
                        ? Icons.storefront_outlined
                        : Icons.person_search_outlined,
                    color: selected ? paperColor : inkColor,
                    size: 23,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(role.label, style: sectionTitleStyle),
                      const SizedBox(height: 5),
                      Text(details, style: secondaryStyle),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked,
                  color: selected ? brandInk : mutedColor,
                  size: 21,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
