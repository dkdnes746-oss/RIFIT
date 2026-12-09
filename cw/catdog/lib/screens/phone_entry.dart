import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class PsigPhoneEntry extends StatefulWidget {
  const PsigPhoneEntry({
    required this.available,
    required this.onPreview,
    required this.onEmergency,
    required this.onHospitals,
    super.key,
  });

  final bool available;
  final VoidCallback onPreview, onEmergency, onHospitals;

  @override
  State<PsigPhoneEntry> createState() => _PsigPhoneEntryState();
}

class _PsigPhoneEntryState extends State<PsigPhoneEntry> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  Timer? _timer;
  String? _verification;
  String? _message;
  bool _working = false;
  bool _consent = false;
  int _wait = 0;
  int _attempt = 0;
  int? _resendToken;

  @override
  void dispose() {
    _timer?.cancel();
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  String? _number() {
    final raw = _phone.text.replaceAll(RegExp(r'[\s()-]'), '');
    final number = raw.startsWith('+82') ? '0${raw.substring(3)}' : raw;
    return RegExp(r'^010\d{8}$').hasMatch(number)
        ? '+82${number.substring(1)}'
        : null;
  }

  String _error(FirebaseAuthException error) => switch (error.code) {
    'invalid-verification-code' => '인증번호를 다시 확인해 주세요.',
    'session-expired' => '인증 시간이 지났어요. 인증번호를 다시 받아 주세요.',
    'too-many-requests' || 'quota-exceeded' => '요청이 많아요. 잠시 후 다시 시도해 주세요.',
    'network-request-failed' => '인터넷 연결을 확인해 주세요.',
    'operation-not-allowed' => '아직 전화번호 로그인을 사용할 수 없습니다.',
    _ => '휴대폰 인증을 진행하지 못했어요. 잠시 후 다시 시도해 주세요.',
  };

  void _beginWait() {
    _timer?.cancel();
    _wait = 60;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _wait <= 1) {
        timer.cancel();
        if (mounted) setState(() => _wait = 0);
      } else {
        setState(() => _wait--);
      }
    });
  }

  Future<void> _send() async {
    final number = _number();
    if (number == null || !_consent) {
      setState(
        () => _message = number == null
            ? '010으로 시작하는 휴대폰 번호를 입력해 주세요.'
            : '휴대폰 인증 안내를 확인해 주세요.',
      );
      return;
    }
    final token = ++_attempt;
    setState(() {
      _message = null;
      _working = true;
      _verification = null;
      _code.clear();
      _beginWait();
    });
    try {
      final auth = FirebaseAuth.instance;
      await auth.setLanguageCode('ko');
      await auth.verifyPhoneNumber(
        phoneNumber: number,
        forceResendingToken: _resendToken,
        timeout: const Duration(seconds: 60),
        verificationCompleted: (credential) async {
          if (!mounted || token != _attempt) return;
          await _signIn(credential);
        },
        verificationFailed: (error) {
          if (!mounted || token != _attempt) return;
          setState(() {
            _working = false;
            _message = _error(error);
          });
        },
        codeSent: (id, resendToken) {
          if (!mounted || token != _attempt) return;
          setState(() {
            _verification = id;
            _working = false;
            _resendToken = resendToken;
          });
        },
        codeAutoRetrievalTimeout: (id) {
          if (!mounted || token != _attempt) return;
          setState(() {
            _verification ??= id;
            _working = false;
          });
        },
      );
    } on FirebaseAuthException catch (error) {
      if (mounted && token == _attempt) {
        setState(() {
          _working = false;
          _message = _error(error);
        });
      }
    }
  }

  Future<void> _signIn(PhoneAuthCredential credential) async {
    setState(() {
      _working = true;
      _message = null;
    });
    try {
      await FirebaseAuth.instance.signInWithCredential(credential);
    } on FirebaseAuthException catch (error) {
      if (mounted) {
        setState(() {
          _working = false;
          _message = _error(error);
        });
      }
    }
  }

  void _confirm() {
    final id = _verification;
    final code = _code.text.trim();
    if (id == null || !RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _message = '문자로 받은 인증번호 6자리를 입력해 주세요.');
      return;
    }
    unawaited(
      _signIn(PhoneAuthProvider.credential(verificationId: id, smsCode: code)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'PSIG',
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '평소와 다른 순간을\n기록해 보세요.',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      height: 1.25,
                      letterSpacing: -.65,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text('반려동물 건강 체크와 돌봄 기록'),
                  const SizedBox(height: 19),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Image.asset(
                      'assets/images/mocha.jpg',
                      height: 140,
                      fit: BoxFit.cover,
                      alignment: const Alignment(0, -.37),
                      excludeFromSemantics: true,
                    ),
                  ),
                  const SizedBox(height: 22),
                  if (widget.available) ...[
                    TextField(
                      controller: _phone,
                      enabled: !_working && _verification == null,
                      keyboardType: TextInputType.phone,
                      autofillHints: const [AutofillHints.telephoneNumber],
                      decoration: const InputDecoration(
                        labelText: '휴대폰 번호',
                        hintText: '01012345678',
                      ),
                    ),
                    if (_verification == null)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: const Text(
                          '계정 확인을 위해 휴대폰 번호를 Firebase 인증에 사용하는 데 동의합니다.',
                        ),
                        value: _consent,
                        onChanged: _working
                            ? null
                            : (value) =>
                                  setState(() => _consent = value ?? false),
                      )
                    else ...[
                      const SizedBox(height: 10),
                      TextField(
                        controller: _code,
                        enabled: !_working,
                        keyboardType: TextInputType.number,
                        autofillHints: const [AutofillHints.oneTimeCode],
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ],
                        decoration: const InputDecoration(labelText: '문자 인증번호'),
                        onSubmitted: (_) => _confirm(),
                      ),
                      TextButton(
                        onPressed: _wait == 0 && !_working ? _send : null,
                        child: Text(
                          _wait == 0 ? '인증번호 다시 보내기' : '다시 보내기까지 $_wait초',
                        ),
                      ),
                      TextButton(
                        onPressed: _working
                            ? null
                            : () => setState(() {
                                _verification = null;
                                _resendToken = null;
                                _message = null;
                              }),
                        child: const Text('휴대폰 번호 바꾸기'),
                      ),
                    ],
                    if (_message case final message?)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          message,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),
                    if (_working) const LinearProgressIndicator(),
                    FilledButton(
                      onPressed:
                          _working || (_verification == null && _wait > 0)
                          ? null
                          : _verification == null
                          ? _send
                          : _confirm,
                      child: Text(
                        _verification == null ? '인증번호 받기' : '휴대폰 번호로 로그인',
                      ),
                    ),
                  ] else
                    const Text('Firebase 앱 연결 대기'),
                  const SizedBox(height: 7),
                  OutlinedButton(
                    onPressed: _working ? null : widget.onPreview,
                    child: const Text('예시로 둘러보기'),
                  ),
                  const SizedBox(height: 7),
                  Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      TextButton(
                        onPressed: widget.onEmergency,
                        child: const Text('응급 안내'),
                      ),
                      TextButton(
                        onPressed: widget.onHospitals,
                        child: const Text('동물병원 찾기'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
