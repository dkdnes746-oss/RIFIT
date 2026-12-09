import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'auth_browser_stub.dart'
    if (dart.library.js_interop) 'auth_browser.dart';
import 'firebase_options.dart';
import 'home_logo.dart';

class _AuthIssue implements Exception {
  const _AuthIssue(this.message);
  final String message;
  @override
  String toString() => message;
}

const _personalDomains = {
  'gmail.com',
  'googlemail.com',
  'naver.com',
  'daum.net',
  'hanmail.net',
  'kakao.com',
  'nate.com',
  'outlook.com',
  'hotmail.com',
  'live.com',
  'yahoo.com',
  'icloud.com',
  'me.com',
  'proton.me',
  'protonmail.com',
};

String _companyEmail(String raw) {
  final email = raw.trim().toLowerCase();
  if (email.length > 254 ||
      !RegExp(r'^[^\s@]+@(?:[a-z0-9-]+\.)+[a-z]{2,63}$').hasMatch(email)) {
    throw const _AuthIssue('회사 이메일 주소를 확인해 주세요.');
  }
  if (_personalDomains.contains(email.split('@').last)) {
    throw const _AuthIssue('회사에서 사용하는 도메인의 이메일을 입력해 주세요.');
  }
  return email;
}

String? _linkCode(Uri uri) {
  for (var i = 0; i < 3; i++) {
    final params = uri.queryParameters;
    if (params['mode'] == 'signIn' &&
        (params['oobCode']?.isNotEmpty ?? false)) {
      return params['oobCode'];
    }
    final nested = params['link'] ?? params['deep_link_id'];
    if (nested == null) break;
    final parsed = Uri.tryParse(nested);
    if (parsed == null) break;
    uri = parsed;
  }
  return null;
}

Map<String, dynamic> _decode(http.Response response) {
  final raw = jsonDecode(utf8.decode(response.bodyBytes));
  if (raw is! Map<String, dynamic>) throw const FormatException();
  return raw;
}

class CorporateSession extends ChangeNotifier {
  String _refresh = '';
  String _idToken = '';
  String? _code;
  DateTime _expires = DateTime.fromMillisecondsSinceEpoch(0);
  int _generation = 0;
  Future<String>? _refreshing;
  bool get signedIn => _refresh.isNotEmpty;
  bool get hasLoginLink => _code != null;
  String get suggestedEmail => readAuthSession('rifit.loginEmail') ?? '';

  String get _key {
    final options = webFirebaseOptions();
    if (options == null) {
      throw const _AuthIssue('회사 로그인 설정을 확인할 수 없습니다. 운영 담당자에게 문의해 주세요.');
    }
    return options.apiKey;
  }

  Future<void> restore() async {
    _code = _linkCode(Uri.base);
    if (_code != null) {
      clearLoginLocation();
      _forget();
      return;
    }
    _refresh = readAuthSession('rifit.refresh') ?? '';
  }

  Future<void> sendLink(String raw) async {
    final email = _companyEmail(raw);
    await _identity('accounts:sendOobCode', {
      'requestType': 'EMAIL_SIGNIN',
      'email': email,
      'canHandleCodeInApp': true,
      'continueUrl': '${Uri.base.origin}/',
    });
    writeAuthSession('rifit.loginEmail', email);
  }

  Future<void> finishLink(String raw) async {
    final email = _companyEmail(raw);
    if (_code == null) throw const _AuthIssue('이메일에서 로그인 링크를 다시 열어 주세요.');
    final credentials = await _identity('accounts:signInWithEmailLink', {
      'email': email,
      'oobCode': _code,
    });
    _save(
      credentials['idToken'],
      credentials['refreshToken'],
      credentials['expiresIn'],
    );
    _code = null;
    writeAuthSession('rifit.loginEmail', null);
    notifyListeners();
  }

  void discardLink() {
    _code = null;
    notifyListeners();
  }

  Uri _endpoint(String host, String path) {
    const port = int.fromEnvironment('FIREBASE_AUTH_EMULATOR_PORT');
    final local = Uri.base.host;
    if (port > 0 &&
        port < 65536 &&
        {'localhost', '127.0.0.1', '::1'}.contains(local)) {
      return Uri(
        scheme: 'http',
        host: local,
        port: port,
        path: '/$host$path',
        queryParameters: {'key': _key},
      );
    }
    return Uri.https(host, path, {'key': _key});
  }

  Future<Map<String, dynamic>> _identity(
    String method,
    Map<String, dynamic> body,
  ) async {
    final uri = _endpoint('identitytoolkit.googleapis.com', '/v1/$method');
    try {
      final resp = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 20));
      final json = _decode(resp);
      if (resp.statusCode != 200) {
        final code = json['error']?['message']?.toString().split(' ').first;
        throw _AuthIssue(switch (code) {
          'INVALID_OOB_CODE' ||
          'EXPIRED_OOB_CODE' ||
          'INVALID_EMAIL' => '주소를 확인해 주세요. 링크가 만료되었으면 새 링크를 받으세요.',
          'TOO_MANY_ATTEMPTS_TRY_LATER' => '요청이 많습니다. 잠시 후 새 링크를 받아 주세요.',
          'UNAUTHORIZED_DOMAIN' ||
          'UNAUTHORIZED_CONTINUE_URI' ||
          'OPERATION_NOT_ALLOWED' =>
            '회사 이메일 로그인이 아직 설정되지 않았습니다. 운영 담당자에게 문의해 주세요.',
          _ => '인증 요청을 완료하지 못했습니다. 잠시 후 다시 시도해 주세요.',
        });
      }
      return json;
    } on _AuthIssue {
      rethrow;
    } catch (_) {
      throw const _AuthIssue('인증 서버에 연결하지 못했습니다. 연결 상태를 확인해 주세요.');
    }
  }

  void _save(dynamic id, dynamic refresh, dynamic seconds) {
    if (id is! String || id.isEmpty || refresh is! String || refresh.isEmpty) {
      throw const _AuthIssue('로그인 정보를 확인할 수 없습니다. 새 링크를 받아 주세요.');
    }
    _idToken = id;
    _refresh = refresh;
    _expires = DateTime.now().add(
      Duration(seconds: int.tryParse('$seconds') ?? 3600),
    );
    writeAuthSession('rifit.refresh', refresh);
  }

  Future<String> token() async {
    if (!signedIn) throw const _AuthIssue('회사 이메일로 로그인해 주세요.');
    if (_idToken.isNotEmpty &&
        _expires.isAfter(DateTime.now().add(const Duration(minutes: 2)))) {
      return _idToken;
    }
    final pending = _refreshing;
    if (pending != null) return pending;
    final op = _rotate(_generation);
    _refreshing = op;
    try {
      return await op;
    } finally {
      if (identical(_refreshing, op)) _refreshing = null;
    }
  }

  Future<String> _rotate(int generation) async {
    final uri = _endpoint('securetoken.googleapis.com', '/v1/token');
    try {
      final resp = await http
          .post(
            uri,
            body: {'grant_type': 'refresh_token', 'refresh_token': _refresh},
          )
          .timeout(const Duration(seconds: 20));
      if (generation != _generation) throw const _AuthIssue('로그인 세션이 변경되었습니다.');
      final json = _decode(resp);
      if (resp.statusCode != 200) {
        final code = json['error']?['message'];
        if ([
          'TOKEN_EXPIRED',
          'USER_DISABLED',
          'USER_NOT_FOUND',
          'INVALID_REFRESH_TOKEN',
          'INVALID_GRANT',
        ].contains(code)) {
          await signOut();
          throw const _AuthIssue('로그인이 만료되었습니다. 새 링크를 받아 주세요.');
        }
        throw const _AuthIssue('로그인을 확인할 수 없습니다. 잠시 후 다시 시도해 주세요.');
      }
      _save(json['id_token'], json['refresh_token'], json['expires_in']);
      return _idToken;
    } on _AuthIssue {
      rethrow;
    } catch (_) {
      throw const _AuthIssue('인증 서버에 연결하지 못했습니다. 연결 상태를 확인해 주세요.');
    }
  }

  Future<Map<String, dynamic>> _api(
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    final uri = Uri.base
        .resolve('/api/membership$path')
        .replace(queryParameters: query);
    final headers = {
      'Authorization': 'Bearer ${await token()}',
      'Content-Type': 'application/json',
    };
    try {
      final resp =
          await (body == null
                  ? http.get(uri, headers: headers)
                  : http.post(uri, headers: headers, body: jsonEncode(body)))
              .timeout(const Duration(seconds: 25));
      final json = _decode(resp);
      if (resp.statusCode == 401) {
        await signOut();
        throw const _AuthIssue('로그인이 만료되었습니다. 새 링크를 받아 주세요.');
      }
      if (resp.statusCode != 200) {
        throw _AuthIssue(json['error']?.toString() ?? '가입 요청을 처리할 수 없습니다.');
      }
      return Map<String, dynamic>.from(json['result'] as Map);
    } on _AuthIssue {
      rethrow;
    } catch (_) {
      throw const _AuthIssue('기업 승인 서버에 연결하지 못했습니다. 잠시 후 다시 시도해 주세요.');
    }
  }

  void _forget() {
    _generation++;
    _refreshing = null;
    _idToken = _refresh = '';
    writeAuthSession('rifit.refresh', null);
  }

  Future<void> signOut() async {
    _forget();
    _code = null;
    writeAuthSession('rifit.loginEmail', null);
    notifyListeners();
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({
    super.key,
    required this.session,
    required this.onHome,
    this.openLegal,
  });
  final VoidCallback? openLegal;
  final VoidCallback onHome;
  final CorporateSession session;
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  late final TextEditingController email = TextEditingController(
    text: widget.session.suggestedEmail,
  );
  bool busy = false;
  String? sent, error;
  @override
  void dispose() {
    email.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    final finish = widget.session.hasLoginLink;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (finish) {
        await widget.session.finishLink(email.text);
      } else {
        await widget.session.sendLink(email.text);
        if (mounted) setState(() => sent = email.text.trim());
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final link = widget.session.hasLoginLink;
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, bounds) {
            final wide = bounds.maxWidth >= 780;
            final brand = Container(
              constraints: BoxConstraints(minHeight: wide ? 400 : 0),
              padding: EdgeInsets.all(wide ? 40 : 24),
              color: const Color(0xff182b40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  RifitHomeLogo(
                    onPressed: widget.onHome,
                    textStyle: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 32,
                      letterSpacing: -1,
                      color: Colors.white,
                    ),
                  ),
                  SizedBox(height: wide ? 100 : 22),
                  Text(
                    'BPO 입찰과 제안',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '사용기업과 운영기업을 연결합니다.',
                    style: TextStyle(color: Color(0xffd8e4ec), height: 1.5),
                  ),
                ],
              ),
            );
            final form = Padding(
              padding: EdgeInsets.all(wide ? 40 : 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    link
                        ? '회사 이메일 확인'
                        : sent == null
                        ? '회사 이메일 로그인'
                        : '메일함을 확인해 주세요',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    link
                        ? '링크를 받은 회사 이메일 주소로 로그인을 완료하세요.'
                        : sent == null
                        ? '회사 이메일로 일회용 로그인 링크를 보내드립니다. 처음 이용할 때는 기업 승인을 거칩니다.'
                        : '$sent 주소로 보낸 로그인 링크를 열어 주세요.',
                  ),
                  const SizedBox(height: 24),
                  if (sent == null || link)
                    TextField(
                      controller: email,
                      enabled: !busy,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      autofillHints: const [AutofillHints.email],
                      onSubmitted: (_) => submit(),
                      decoration: const InputDecoration(
                        labelText: '회사 이메일',
                        hintText: 'name@company.co.kr',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          error!,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),
                    ),
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: busy ? null : submit,
                    child: Text(
                      busy
                          ? '처리 중…'
                          : link
                          ? '로그인 완료'
                          : sent != null
                          ? '로그인 링크 다시 받기'
                          : '로그인 링크 받기',
                    ),
                  ),
                  if (widget.openLegal != null)
                    TextButton(
                      onPressed: widget.openLegal,
                      child: const Text('이용약관·개인정보·증빙 처리 안내'),
                    ),
                  if (sent != null || link)
                    TextButton(
                      onPressed: busy
                          ? null
                          : () {
                              widget.session.discardLink();
                              setState(() {
                                sent = null;
                                error = null;
                              });
                            },
                      child: Text(link ? '새 로그인 링크 받기' : '이메일 주소 변경'),
                    ),
                ],
              ),
            );
            return Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: wide ? 32 : 14,
                  vertical: 20,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 940),
                  child: Material(
                    color: theme.colorScheme.surface,
                    clipBehavior: Clip.antiAlias,
                    borderRadius: BorderRadius.circular(16),
                    child: wide
                        ? Row(
                            children: [
                              Expanded(child: brand),
                              Expanded(child: form),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [brand, form],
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
}

class ApprovalPage extends StatefulWidget {
  const ApprovalPage({
    super.key,
    required this.session,
    required this.retry,
    required this.onHome,
    this.openLegal,
  });
  final VoidCallback? openLegal;
  final CorporateSession session;
  final VoidCallback retry;
  final VoidCallback onHome;
  @override
  State<ApprovalPage> createState() => _ApprovalPageState();
}

class _ApprovalPageState extends State<ApprovalPage> {
  Map<String, dynamic>? status;
  final name = TextEditingController();
  String role = 'buyer';
  final consents = {'terms': false, 'privacy': false, 'evidence': false};
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> load({bool apply = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.session._api(
        apply ? '/apply' : '',
        body: apply
            ? {
                'role': role,
                'name': name.text.trim(),
                'consents': {...consents, 'version': '2026-12'},
              }
            : null,
      );
      if (!mounted) return;
      if (result['state'] == 'approved') {
        widget.retry();
        return;
      }
      setState(() {
        status = result;
        name.text = result['name'] as String? ?? '';
        role = result['role'] as String? ?? 'buyer';
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = status;
    final waiting = s?['state'] == 'pending';
    final registered = s?['registered'] == true;
    final inactive = s?['state'] == 'inactive';
    final renewConsent = s?['state'] == 'consent';
    return Scaffold(
      appBar: AppBar(
        title: RifitHomeLogo(onPressed: widget.onHome),
        actions: [
          TextButton(
            onPressed: widget.session.signOut,
            child: const Text('로그아웃'),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 20),
                  Text(
                    waiting ? '기업 승인 대기 중' : '기업 소속 확인',
                    style: theme.textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 10),
                  if (s != null) ...[
                    Text(s['email'] as String? ?? ''),
                    const SizedBox(height: 12),
                    if (inactive)
                      const Text('현재 기업 소속이 비활성 상태입니다. 회사 관리자에게 문의해 주세요.')
                    else if (renewConsent)
                      Text("${s['name']}의 신청을 검토하려면 최신 약관과 처리 안내를 확인해 주세요.")
                    else
                      Text(
                        waiting
                            ? (registered
                                  ? '회사 관리자가 가입 요청을 검토하고 있습니다.'
                                  : 'RIFIT 운영 담당자가 회사명과 도메인을 확인하고 있습니다.')
                            : (registered
                                  ? '${s['name']}의 관리자에게 구성원 가입을 요청하세요.'
                                  : '회사명과 유형을 제출하면 RIFIT 운영 담당자가 도메인을 승인합니다.'),
                      ),
                    if (s['state'] == 'rejected')
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          '이전 신청이 반려되었습니다. 소속 정보를 확인한 후 다시 신청할 수 있습니다.',
                        ),
                      ),
                    const SizedBox(height: 20),
                    if (!waiting &&
                        !registered &&
                        !inactive &&
                        !renewConsent) ...[
                      TextField(
                        controller: name,
                        enabled: !busy,
                        maxLength: 100,
                        decoration: const InputDecoration(
                          labelText: '회사명',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        key: ValueKey(role),
                        initialValue: role,
                        decoration: const InputDecoration(labelText: '기업 유형'),
                        items: const [
                          DropdownMenuItem(
                            value: 'buyer',
                            child: Text('BPO 사용기업'),
                          ),
                          DropdownMenuItem(
                            value: 'operator',
                            child: Text('BPO 운영기업'),
                          ),
                        ],
                        onChanged: busy
                            ? null
                            : (value) => setState(() => role = value!),
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (!waiting && !inactive) ...[
                      Text('필수 동의', style: theme.textTheme.titleMedium),
                      if (widget.openLegal != null)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: widget.openLegal,
                            child: const Text('약관과 처리 안내 전문 보기'),
                          ),
                        ),
                      for (final entry in const {
                        'terms': '서비스 이용약관에 동의합니다.',
                        'privacy': '개인정보 수집·이용에 동의합니다.',
                        'evidence': '기업 증빙 자료 처리 안내에 동의합니다.',
                      }.entries)
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Text(entry.value),
                          value: consents[entry.key],
                          onChanged: busy
                              ? null
                              : (checked) => setState(
                                  () => consents[entry.key] = checked == true,
                                ),
                        ),
                      const SizedBox(height: 12),
                    ],
                    FilledButton(
                      onPressed:
                          busy ||
                              (!waiting &&
                                  !inactive &&
                                  consents.containsValue(false))
                          ? null
                          : () => load(apply: !waiting && !inactive),
                      child: Text(
                        waiting || inactive
                            ? '승인 상태 확인'
                            : renewConsent
                            ? '필수 동의 제출'
                            : '기업 승인 요청',
                      ),
                    ),
                  ] else if (busy)
                    const LinearProgressIndicator(),
                  if (error != null) ...[
                    const SizedBox(height: 16),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                    TextButton(
                      onPressed: busy ? null : load,
                      child: const Text('다시 조회'),
                    ),
                  ],
                  if (s?['platformAdmin'] == true) ...[
                    const SizedBox(height: 28),
                    const Divider(),
                    MembersPage(
                      session: widget.session,
                      platformAdmin: true,
                      companyAdmin: false,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class MembersPage extends StatefulWidget {
  const MembersPage({
    super.key,
    required this.session,
    this.platformAdmin = false,
    this.companyAdmin = true,
  });
  final CorporateSession session;
  final bool platformAdmin, companyAdmin;
  @override
  State<MembersPage> createState() => _MembersPageState();
}

class _MembersPageState extends State<MembersPage> {
  late String scope = widget.companyAdmin ? 'company' : 'platform';
  List<dynamic> rows = [];
  String? next, error;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool more = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.session._api(
        '/queue',
        query: {'scope': scope, if (more && next != null) 'cursor': next!},
      );
      if (!mounted) return;
      setState(() {
        rows = [if (more) ...rows, ...result['rows'] as List];
        next = result['nextCursor'] as String?;
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> decide(Map row, String choice) async {
    final label = choice == 'approve' ? '승인' : '반려';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$label 확인'),
        content: Text("${row['name']} · ${row['email']} 신청을 $label할까요?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(label),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.session._api(
        '/decide',
        body: {'uid': row['uid'], 'decision': choice},
      );
      if (mounted) {
        setState(
          () => rows = rows
              .where((record) => record['uid'] != row['uid'])
              .toList(),
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          scope == 'company' ? '구성원 가입 승인' : '신규 기업 승인',
          style: theme.textTheme.headlineSmall,
        ),
        if (widget.platformAdmin && widget.companyAdmin)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Wrap(
              spacing: 8,
              children: [
                for (final entry in {
                  'company': '우리 회사 구성원',
                  'platform': '신규 기업',
                }.entries)
                  ChoiceChip(
                    label: Text(entry.value),
                    selected: scope == entry.key,
                    onSelected: busy
                        ? null
                        : (_) {
                            if (scope != entry.key) {
                              setState(() {
                                scope = entry.key;
                                rows = [];
                                next = null;
                              });
                              load();
                            }
                          },
                  ),
              ],
            ),
          ),
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          Semantics(
            liveRegion: true,
            child: Text(
              error!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        if (!busy && rows.isEmpty && error == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('승인을 기다리는 신청이 없습니다.'),
          ),
        for (final row in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(row['name'], style: theme.textTheme.titleMedium),
                Text(
                  "${row['email']} · ${row['role'] == 'buyer' ? '사용기업' : '운영기업'}",
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: busy ? null : () => decide(row, 'approve'),
                      child: const Text('승인'),
                    ),
                    TextButton(
                      onPressed: busy ? null : () => decide(row, 'reject'),
                      child: const Text('반려'),
                    ),
                  ],
                ),
                const Divider(),
              ],
            ),
          ),
        Wrap(
          spacing: 8,
          children: [
            TextButton(
              onPressed: busy ? null : load,
              child: const Text('새로고침'),
            ),
            if (next != null)
              TextButton(
                onPressed: busy ? null : () => load(more: true),
                child: const Text('더 보기'),
              ),
          ],
        ),
      ],
    );
  }
}
