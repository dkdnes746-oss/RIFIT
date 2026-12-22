part of 'workspace_access_view.dart';

String? _emailError(String? value) {
  final email = (value ?? '').trim();
  if (email.isEmpty) return '이메일을 입력하세요.';
  return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)
      ? null
      : '올바른 이메일 주소를 입력하세요.';
}

ThemeData _accessTheme(ThemeData base) {
  final outline = OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: const BorderSide(color: _border),
  );
  return base.copyWith(
    visualDensity: VisualDensity.standard,
    colorScheme: base.colorScheme.copyWith(
      primary: _deepTeal,
      secondary: _deepTeal,
      onSurface: _ink,
      surface: Colors.white,
    ),
    textTheme: base.textTheme.apply(
      fontFamily: 'Pretendard',
      bodyColor: _ink,
      displayColor: _ink,
    ),
    inputDecorationTheme: InputDecorationThemeData(
      border: outline,
      enabledBorder: outline,
      focusedBorder: outline.copyWith(
        borderSide: const BorderSide(color: _deepTeal, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      constraints: const BoxConstraints(minHeight: 50),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style:
          FilledButton.styleFrom(
            minimumSize: const Size(0, 50),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            backgroundColor: _charcoal,
            foregroundColor: Colors.white,
            textStyle: const TextStyle(
              fontFamily: 'Pretendard',
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused)
                  ? const BorderSide(color: _teal, width: 2)
                  : null,
            ),
          ),
    ),
    textButtonTheme: TextButtonThemeData(
      style:
          TextButton.styleFrom(
            foregroundColor: _deepTeal,
            alignment: Alignment.centerLeft,
            minimumSize: const Size(44, 44),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused)
                  ? const BorderSide(color: _deepTeal, width: 2)
                  : null,
            ),
          ),
    ),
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
  Widget build(BuildContext context) => Theme(
    data: _accessTheme(Theme.of(context)),
    child: Scaffold(
      backgroundColor: Colors.white,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final split = constraints.maxWidth >= 960;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (split) const Expanded(flex: 55, child: _AccessBrandPanel()),
              Expanded(
                flex: 45,
                child: SafeArea(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: split ? 32 : 24,
                      vertical: split ? 36 : 22,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight:
                            (constraints.maxHeight -
                                    (split ? 72 : 44) -
                                    MediaQuery.paddingOf(context).vertical)
                                .clamp(0.0, double.infinity),
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 400),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton(
                                  onPressed: onHome,
                                  child: const _AccessLogo(
                                    width: 124,
                                    semanticLabel: '리핏 홈',
                                  ),
                                ),
                              ),
                              SizedBox(height: split ? 40 : 34),
                              if (beforeTitle != null) ...[
                                beforeTitle!,
                                const SizedBox(height: 20),
                              ],
                              Semantics(
                                header: true,
                                child: Text(
                                  title,
                                  style: TextStyle(
                                    fontSize: split ? 32 : 28,
                                    height: 1.2,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                description,
                                style: const TextStyle(
                                  fontSize: 15,
                                  height: 1.55,
                                  color: _muted,
                                ),
                              ),
                              const SizedBox(height: 24),
                              ...content,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _AccessLogo extends StatelessWidget {
  const _AccessLogo({
    required this.width,
    this.semanticLabel = '리핏 · HR BPO PLATFORM',
  });
  final double width;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/brand/rifit-lockup.png',
    width: width,
    semanticLabel: semanticLabel,
  );
}

class _AccessBrandPanel extends StatelessWidget {
  const _AccessBrandPanel();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: _charcoal,
      gradient: RadialGradient(
        center: Alignment(.80, .85),
        radius: .97,
        colors: [Color(0xFF203A3C), _charcoal],
      ),
    ),
    child: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final inset = (constraints.maxWidth * .105).clamp(30.0, 92.0);
          final tall = constraints.maxHeight >= 760;
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(inset, tall ? 56 : 32, inset, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.all(Radius.circular(7)),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                    child: _AccessLogo(width: 120),
                  ),
                ),
                SizedBox(height: tall ? 124 : 62),
                Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: '업체는 데이터로 비교하고\n'),
                      const TextSpan(
                        text: '기회는 리핏에서 찾다',
                        style: TextStyle(color: _teal),
                      ),
                    ],
                  ),
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: (constraints.maxWidth * .066)
                        .clamp(32, 55)
                        .toDouble(),
                    height: 1.23,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: tall ? 104 : 62),
                const ExcludeSemantics(
                  child: Row(
                    children: [
                      Expanded(child: _GraphicCard(index: 0, label: '기업정보')),
                      SizedBox(width: 12),
                      Expanded(child: _GraphicCard(index: 1, label: '업체비교')),
                      SizedBox(width: 12),
                      Expanded(child: _GraphicCard(index: 2, label: '입찰공고')),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

class _GraphicCard extends StatelessWidget {
  const _GraphicCard({required this.index, required this.label});
  final int index;
  final String label;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: reduced
          ? Duration.zero
          : Duration(milliseconds: 450 + 85 * index),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) =>
          Transform.translate(offset: Offset(0, (1 - value) * 8), child: child),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF30454A), Color(0xFF232F35)],
          ),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF51676A)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x26101D20),
              offset: Offset(0, 6),
              blurRadius: 14,
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 78,
                width: double.infinity,
                child: CustomPaint(painter: _FeatureDiagram(index)),
              ),
              const SizedBox(height: 12),
              Text(
                label,
                style: const TextStyle(
                  color: Color(0xFFE6F3F2),
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeatureDiagram extends CustomPainter {
  const _FeatureDiagram(this.kind);
  final int kind;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate((size.width - 70) / 2, 0);
    final teal = Paint()..color = _teal;
    final light = Paint()..color = const Color(0xFF8AB5B4);
    final dark = Paint()..color = const Color(0xFF638184);
    void bar(double x, double y, double width, double height, Paint paint) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, width, height),
          const Radius.circular(4),
        ),
        paint,
      );
    }

    switch (kind) {
      case 0:
        final arc = Paint()
          ..color = dark.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..strokeCap = StrokeCap.round;
        const ring = Rect.fromLTWH(10, 6, 51, 51);
        canvas.drawArc(ring, 1.12, 3.75, false, arc);
        canvas.drawArc(ring, -1.36, 2.15, false, arc..color = _teal);
        bar(24, 31, 24, 3, light);
        bar(14, 68, 42, 3, dark);
      case 1:
        bar(3, 66, 64, 2, dark);
        bar(9, 40, 12, 23, dark);
        bar(29, 25, 12, 38, light);
        bar(49, 11, 12, 52, teal);
      case 2:
        for (final y in [14.0, 35.0, 56.0]) {
          bar(4, y - 3, 10, 10, y == 56 ? dark : teal);
          bar(22, y, y == 35 ? 40 : 48, 3, light);
          if (y != 56) {
            canvas.drawPath(
              Path()
                ..moveTo(6, y + 2)
                ..lineTo(9, y + 4)
                ..lineTo(13, y - 1),
              Paint()
                ..color = _charcoal
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.5,
            );
          }
        }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FeatureDiagram oldDelegate) =>
      oldDelegate.kind != kind;
}

class _SignupSteps extends StatelessWidget {
  const _SignupSteps({required this.current});
  final int current;

  @override
  Widget build(BuildContext context) {
    const labels = ['계정 정보', '기업 유형', '기업 정보', '가입 완료'];
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Wrap(
        spacing: 7,
        runSpacing: 6,
        children: [
          for (var i = 0; i < labels.length; i++)
            Semantics(
              selected: current == i + 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: current == i + 1 ? _mint : const Color(0xFFF5F7F7),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 6,
                  ),
                  child: Text(
                    '0${i + 1} ${labels[i]}',
                    style: TextStyle(
                      fontSize: 12,
                      color: current == i + 1 ? _deepTeal : _muted,
                      fontWeight: current == i + 1
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PasswordInput extends StatefulWidget {
  const _PasswordInput({
    required this.controller,
    required this.label,
    required this.enabled,
    required this.signup,
    required this.validator,
    this.onSubmit,
  });

  final TextEditingController controller;
  final String label;
  final bool enabled;
  final bool signup;
  final FormFieldValidator<String> validator;
  final VoidCallback? onSubmit;

  @override
  State<_PasswordInput> createState() => _PasswordInputState();
}

class _PasswordInputState extends State<_PasswordInput> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    enabled: widget.enabled,
    obscureText: !_visible,
    autocorrect: false,
    enableSuggestions: false,
    autofillHints: [
      widget.signup ? AutofillHints.newPassword : AutofillHints.password,
    ],
    textInputAction: widget.onSubmit == null
        ? TextInputAction.next
        : TextInputAction.done,
    onFieldSubmitted: (_) => widget.onSubmit?.call(),
    decoration: InputDecoration(
      labelText: widget.label,
      suffixIcon: IconButton(
        onPressed: widget.enabled
            ? () => setState(() => _visible = !_visible)
            : null,
        icon: Icon(
          _visible ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        ),
        tooltip: _visible ? '비밀번호 숨기기' : '비밀번호 표시',
      ),
    ),
    validator: widget.validator,
  );
}

class _PasswordResetDialog extends StatefulWidget {
  const _PasswordResetDialog({required this.model, required this.email});
  final WorkspaceController model;
  final String email;

  @override
  State<_PasswordResetDialog> createState() => _PasswordResetDialogState();
}

class _PasswordResetDialogState extends State<_PasswordResetDialog> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);
  bool _sending = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending || _form.currentState?.validate() != true) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    final sent = await widget.model.sendPasswordReset(_email.text.trim());
    if (mounted) {
      setState(() {
        _sending = false;
        _sent = sent;
        _error = sent ? null : widget.model.error;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: _accessTheme(Theme.of(context)),
    child: AlertDialog(
      title: const Text('비밀번호 찾기'),
      content: _sent
          ? const Text('해당 이메일로 가입한 계정이 있으면 비밀번호 재설정 안내를 받을 수 있습니다.')
          : Form(
              key: _form,
              child: TextFormField(
                controller: _email,
                enabled: !_sending,
                autofocus: true,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _send(),
                decoration: InputDecoration(
                  labelText: '이메일',
                  errorText: _error,
                ),
                validator: _emailError,
              ),
            ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
          child: const Text('닫기'),
        ),
        if (!_sent)
          FilledButton(
            onPressed: _sending ? null : _send,
            child: Text(_sending ? '요청 중' : '재설정 메일 보내기'),
          ),
      ],
    ),
  );
}
