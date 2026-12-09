import 'package:flutter/material.dart';

import 'home_logo.dart';
import 'workspace.dart';

typedef _Entry = Map<String, dynamic>;

String _cleanError(Object error) =>
    error.toString().replaceFirst(RegExp(r'^(Bad state|Exception): '), '');
_Entry _entry(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : {};
String _date(dynamic value) {
  final at = DateTime.tryParse(
    value?.toString() ?? '',
  )?.toUtc().add(const Duration(hours: 9));
  return at == null
      ? ''
      : '${at.year}.${at.month.toString().padLeft(2, '0')}.${at.day.toString().padLeft(2, '0')}';
}

class LegalPage extends StatefulWidget {
  const LegalPage({
    super.key,
    required this.back,
    this.onHome,
    this.embedded = false,
  });
  final VoidCallback back;
  final VoidCallback? onHome;
  final bool embedded;
  @override
  State<LegalPage> createState() => _LegalPageState();
}

class _LegalPageState extends State<LegalPage> {
  int index = 0;
  static const titles = ['개인정보처리방침', '서비스 이용약관', '검증자료 제출·이용 안내'];
  static const sections = <List<(String, String)>>[
    [
      (
        '기업 계정과 이용 권한',
        '회사 이메일과 소속 기업을 확인해 사용자에게 기업별 업무 권한을 부여합니다. 회사 도메인과 소속 승인, 계정 및 알림 설정에 필요한 정보를 처리합니다.',
      ),
      (
        '입찰 자료와 고객문의',
        '발주 내용, 초대 업체, 제안서와 심사 기록은 참여 권한에 따라 열람 범위가 달라집니다. 커뮤니티에 작성한 글과 댓글은 같은 기업 역할의 사용자에게 표시됩니다. 고객문의는 소속 기업 단위로 접수하고 관리합니다.',
      ),
      (
        '클라우드와 AI 처리',
        '기업 로그인에는 Firebase Authentication을 사용합니다. 업무 기록과 첨부 문서는 권한을 확인하는 서버를 통해 Firestore 및 Cloud Storage에서 처리합니다. AI 분석을 실행하면 해당 분석에 필요한 자료가 Google Cloud Vertex AI에서 처리됩니다.',
      ),
      (
        '열람·정정·삭제 요청',
        '로그인 후 설정에서 계정 정보를 확인하거나 탈퇴할 수 있습니다. 개인정보 관련 요청은 고객문의 또는 정식 방침에 표시되는 개인정보 문의처로 접수할 수 있습니다.',
      ),
      (
        '정식 방침 확정 전 확인 사항',
        '개인정보처리자와 개인정보 보호 담당자 연락처, 항목별 보유·파기 기간, 수탁 업무와 국외이전 적용 여부 및 세부 조건은 정식 운영 전에 확정해 게시합니다.',
      ),
    ],
    [
      (
        '계정과 서비스 이용',
        'RIFIT은 HR BPO 사용기업과 운영기업이 제안을 주고받고 심사하는 업무 공간입니다. 회사 이메일 인증과 소속 승인을 거친 사용자는 소속 기업에 부여된 권한 안에서 서비스를 이용합니다.',
      ),
      (
        '무료·유료 기능',
        '사용기업은 운영기업 홍보관에서 무료로 업체를 열람하고 제안을 요청할 수 있습니다. 업무 구독, 운영기업 홍보 구독, 건별 지원은 구분됩니다. 계약 금액·기간·제공 범위와 취소 조건은 구입 전에 확인합니다.',
      ),
      (
        '자료 등록과 심사',
        '자료를 올리는 기업은 제공 권한과 내용의 정확성을 확인합니다. 공개할 권한이 없는 개인정보나 다른 기업의 기밀은 등록할 수 없습니다. AI의 예비 점수와 분석 근거를 검토한 뒤 최종 업체 선정은 사용기업 담당자가 결정합니다.',
      ),
      (
        '계정 종료와 계약',
        '계정 탈퇴는 해당 사용자의 개인 로그인과 소속 권한을 종료하는 절차입니다. 회사 공동 업무 기록과 회사 명의 서비스 계약은 별도로 관리합니다. 계약 해지나 결제 관련 요청은 고객문의로 접수할 수 있습니다.',
      ),
      (
        '시행 안내',
        '정식 운영 전에 계약 주체, 유료 서비스 결제·환불 조건, 분쟁 처리 절차, 시행일과 변경 고지 방식을 확정해 게시합니다.',
      ),
    ],
    [
      (
        '제출 전 확인',
        '실적과 주력 분야를 증명하는 자료에 대한 제출 권한을 확인하세요. 직원의 주민등록번호, 계좌번호, 개인 연락처, 고객사 기밀 등 검증에 필요하지 않은 내용은 가리고 제출하세요.',
      ),
      (
        '열람 범위',
        '검증용 근거 자료는 권한을 가진 검토자가 확인합니다. 업체 홍보관에는 공개용 회사 정보와 검증 결과를 표시하며, 제출한 증빙 원본은 공개하지 않습니다. 입찰 제안서와 검증용 자료는 각각의 접근 권한에 따라 관리합니다.',
      ),
      (
        '검증과 보완',
        '증빙 내용과 확인하려는 항목을 대조해 결과를 표시합니다. 보완 요청이 있으면 안내된 내용을 확인해 수정 자료를 제출하세요. 확인 근거가 부족한 항목은 검토 상태를 확인할 수 있습니다.',
      ),
      (
        '정정·철회 문의',
        '자료를 잘못 제출하거나 제3자의 권리가 포함된 사실을 발견하면 고객문의에 자료명과 해당 항목을 적어 정정을 요청하세요. 문의 본문에 원본이나 민감정보를 복사하지 마세요.',
      ),
    ],
  ];
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.embedded)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: widget.back,
              icon: const Icon(Icons.arrow_back),
              label: const Text('돌아가기'),
            ),
          ),
        Text(
          '이용 안내 및 약관',
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        const Text('공개 검토용 초안입니다. 정식 운영 전 확정할 운영자 정보와 고지 사항을 아래에 표시했습니다.'),
        const SizedBox(height: 18),
        Wrap(
          spacing: 6,
          runSpacing: 5,
          children: [
            for (var i = 0; i < titles.length; i++)
              ChoiceChip(
                label: Text(titles[i]),
                selected: i == index,
                onSelected: (_) => setState(() => index = i),
              ),
          ],
        ),
        const SizedBox(height: 20),
        Text(
          titles[index],
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        for (final section in sections[index])
          Padding(
            padding: const EdgeInsets.only(top: 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  section.$1,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                SelectableText(
                  section.$2,
                  style: theme.textTheme.bodyMedium?.copyWith(height: 1.6),
                ),
              ],
            ),
          ),
        const SizedBox(height: 20),
        const Divider(),
        const SizedBox(height: 12),
        const Text(
          '운영 법인명 · 정식 운영 전 공지\n개인정보 문의처 · 정식 운영 전 공지\n시행일 · 정식 운영 전 공지',
          style: TextStyle(height: 1.6),
        ),
      ],
    );
    if (widget.embedded) return content;
    return Scaffold(
      appBar: AppBar(
        title: switch (widget.onHome) {
          final home? => RifitHomeLogo(onPressed: home),
          null => const Text('RIFIT'),
        },
        leading: IconButton(
          tooltip: '돌아가기',
          icon: const Icon(Icons.arrow_back),
          onPressed: widget.back,
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.workspace,
    required this.signOut,
    required this.navigate,
  });
  final Workspace workspace;
  final VoidCallback signOut;
  final ValueChanged<String> navigate;
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  _Entry? settings;
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch([bool? enabled]) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.workspace.act(
        enabled == null ? 'account.settings' : 'account.saveSettings',
        enabled == null ? {} : {'alertEnabled': enabled},
      );
      if (mounted) setState(() => settings = _entry(result));
    } catch (e) {
      if (mounted) setState(() => error = _cleanError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _withdraw() async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _Withdrawal(workspace: widget.workspace, navigate: widget.navigate),
    );
    if (result == true && mounted) widget.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ws = widget.workspace;
    final info = settings;
    final account = info == null
        ? null
        : _AccountSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _SectionTitle('로그인 정보', Icons.badge_outlined),
                const SizedBox(height: 10),
                _Fact(
                  '회사 이메일',
                  '${info['email'] ?? '확인 필요'}',
                  allowFullWidth: true,
                ),
                _Fact('소속 기업', '${ws.data['orgName'] ?? ''}'),
                _Fact('기업 역할', ws.role == 'buyer' ? 'BPO 사용기업' : 'BPO 운영기업'),
                _Fact('계정 권한', ws.data['admin'] == true ? '기업 관리자' : '기업 구성원'),
                if (_date(info['joinedAt']).isNotEmpty)
                  _Fact('가입일', _date(info['joinedAt'])),
                const SizedBox(height: 10),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : widget.signOut,
                    icon: const Icon(Icons.logout, size: 18),
                    label: const Text('이 기기에서 로그아웃'),
                  ),
                ),
              ],
            ),
          );
    final alerts = info == null
        ? null
        : _AccountSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _SectionTitle('알림 설정', Icons.notifications_outlined),
                const SizedBox(height: 10),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '업무 알림 받기',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  value: info['alertEnabled'] != false,
                  onChanged: busy ? null : _fetch,
                ),
                Text(
                  '입찰과 제안의 새 소식을 웹 알림함에 표시합니다. 계정 승인 안내는 항상 확인할 수 있습니다.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.55,
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => widget.navigate('notifications'),
                    icon: const Icon(Icons.arrow_forward, size: 17),
                    label: const Text('알림함 열기'),
                  ),
                ),
              ],
            ),
          );
    final links = _AccountSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _SectionTitle('계정 및 이용 안내', Icons.help_outline),
          const SizedBox(height: 8),
          for (final link in [
            ('이용약관 및 개인정보 안내', 'legal'),
            ('고객문의', 'support'),
            if (ws.data['admin'] == true || ws.data['platformAdmin'] == true)
              ('기업 승인 관리', 'members'),
          ])
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(link.$1, style: theme.textTheme.bodyLarge),
              trailing: const Icon(Icons.chevron_right, size: 20),
              onTap: () => widget.navigate(link.$2),
            ),
        ],
      ),
    );
    final withdrawal = ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      title: Text(
        '회원 탈퇴',
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.error,
        ),
      ),
      subtitle: Text(
        '개인 로그인과 소속 기업 접근 권한을 종료합니다.',
        style: theme.textTheme.bodySmall?.copyWith(height: 1.6),
      ),
      trailing: const Icon(Icons.chevron_right, size: 20),
      onTap: busy || info == null ? null : _withdraw,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            '계정 설정',
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '로그인 계정과 소속 정보를 확인하고 업무 알림을 설정하세요.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 24),
        if (busy) const LinearProgressIndicator(),
        if (error != null) _Failure(error!, onRetry: _fetch),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 750 &&
                account != null &&
                alerts != null) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 11,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [account, withdrawal],
                    ),
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    flex: 10,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [alerts, const SizedBox(height: 16), links],
                    ),
                  ),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (account != null) ...[account, const SizedBox(height: 16)],
                if (alerts != null) ...[alerts, const SizedBox(height: 16)],
                links,
                withdrawal,
              ],
            );
          },
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, this.icon);
  final String title;
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Row(
        children: [
          Icon(icon, size: 21, color: theme.colorScheme.primary),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountSurface extends StatelessWidget {
  const _AccountSurface({
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outline = theme.inputDecorationTheme.border;
    return Material(
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: outline is OutlineInputBorder
            ? outline.borderRadius
            : BorderRadius.circular(12),
        side: BorderSide(color: theme.dividerColor.withValues(alpha: .24)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value, {this.allowFullWidth = false});
  final String label, value;
  final bool allowFullWidth;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = Text(
      label,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    final content = SelectableText(
      value,
      style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(
          height: 1,
          color: theme.colorScheme.onSurface.withValues(alpha: .12),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: LayoutBuilder(
            builder: (context, bounds) {
              if (allowFullWidth && bounds.maxWidth < 290) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [name, const SizedBox(height: 3), content],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 78, child: name),
                  const SizedBox(width: 8),
                  Expanded(child: content),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _Failure extends StatelessWidget {
  const _Failure(this.message, {required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            message,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
        TextButton(onPressed: onRetry, child: const Text('다시 불러오기')),
      ],
    ),
  );
}

class _Withdrawal extends StatefulWidget {
  const _Withdrawal({required this.workspace, required this.navigate});
  final Workspace workspace;
  final ValueChanged<String> navigate;
  @override
  State<_Withdrawal> createState() => _WithdrawalState();
}

class _WithdrawalState extends State<_Withdrawal> {
  bool busy = false, blocked = false;
  String word = '';
  String? error;
  Future<void> _submit() async {
    if (busy || word != '탈퇴') return;
    setState(() {
      busy = true;
      error = null;
      blocked = false;
    });
    try {
      final result = _entry(
        await widget.workspace.act('account.withdraw', {'confirm': true}),
      );
      if (result['withdrawn'] != true) {
        throw const WorkspaceError('계정 종료 상태를 확인할 수 없습니다. 다시 시도해 주세요.');
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          blocked = e is WorkspaceError && e.status == 409;
          error = _cleanError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      scrollable: true,
      title: const Text('회원 탈퇴 확인'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('탈퇴하면 이 계정으로 기업 업무에 접근할 수 없습니다. 기업 공동 기록과 계약은 별도로 관리됩니다.'),
          if (widget.workspace.data['admin'] == true) ...[
            const SizedBox(height: 10),
            const Text('소속 기업의 마지막 관리자는 다른 관리자에게 권한을 인계한 뒤 탈퇴할 수 있습니다.'),
          ],
          const SizedBox(height: 14),
          TextField(
            autofocus: true,
            enabled: !busy,
            decoration: const InputDecoration(
              labelText: '확인 문구',
              helperText: '탈퇴를 입력하세요.',
            ),
            onChanged: (v) => setState(() => word = v),
          ),
          if (error != null) ...[
            const SizedBox(height: 10),
            Semantics(
              liveRegion: true,
              child: Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ],
          if (blocked)
            TextButton(
              onPressed: () {
                Navigator.pop(context, false);
                widget.navigate('support');
              },
              child: const Text('관리자 인계 문의'),
            ),
          if (busy) const LinearProgressIndicator(),
        ],
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context, false),
          child: const Text('취소'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: busy || blocked || word != '탈퇴' ? null : _submit,
          child: const Text('탈퇴 확정'),
        ),
      ],
    ),
  );
}

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({
    super.key,
    required this.workspace,
    required this.navigate,
  });
  final Workspace workspace;
  final ValueChanged<String> navigate;
  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  List<_Entry> items = [];
  bool busy = false, enabled = true, unreadOnly = false;
  int unread = 0;
  String? error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = _entry(await widget.workspace.act('account.notifications'));
      if (mounted) {
        setState(() {
          items = (r['items'] as List? ?? [])
              .whereType<Map>()
              .map((item) => _entry(item))
              .toList();
          unread =
              (r['unread'] as int?) ??
              items.where((item) => item['read'] != true).length;
          enabled = r['alertEnabled'] != false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = _cleanError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String? _route(dynamic value) {
    final route = value?.toString();
    if (route == 'bids' || route == 'review') return route;
    if (route == 'members' &&
        (widget.workspace.data['admin'] == true ||
            widget.workspace.data['platformAdmin'] == true)) {
      return route;
    }
    return null;
  }

  Future<void> _read(_Entry item, {bool open = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (item['read'] != true) {
        await widget.workspace.act('account.readNotification', {
          'id': item['id'],
        });
        if (!mounted) return;
        setState(() {
          item['read'] = true;
          if (unread > 0) unread--;
        });
      }
      final route = _route(item['route']);
      if (open && route != null && mounted) widget.navigate(route);
    } catch (e) {
      if (mounted) setState(() => error = _cleanError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visible = items
        .where((i) => !unreadOnly || i['read'] != true)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 4,
          children: [
            Semantics(
              header: true,
              child: Text(
                '알림함',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: () => widget.navigate('settings'),
              icon: const Icon(Icons.tune_outlined, size: 18),
              label: const Text('알림 설정'),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            ChoiceChip(
              label: const Text('전체'),
              selected: !unreadOnly,
              onSelected: (_) => setState(() => unreadOnly = false),
            ),
            ChoiceChip(
              label: Text('읽지 않음 $unread'),
              selected: unreadOnly,
              onSelected: (_) => setState(() => unreadOnly = true),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (!enabled)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              '업무 알림을 껐습니다. 계정 안내는 계속 표시됩니다.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        if (busy) const LinearProgressIndicator(),
        if (error != null) _Failure(error!, onRetry: _load),
        if (visible.isNotEmpty)
          _AccountSurface(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < visible.length; i++) ...[
                  if (i != 0) const Divider(height: 1),
                  _NotificationRow(
                    item: visible[i],
                    canOpen: _route(visible[i]['route']) != null,
                    busy: busy,
                    read: () => _read(visible[i]),
                    open: () => _read(visible[i], open: true),
                  ),
                ],
              ],
            ),
          )
        else if (!busy && error == null)
          _AccountSurface(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 30),
            child: Row(
              children: [
                Icon(
                  Icons.mark_email_read_outlined,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      unreadOnly ? '모든 알림을 읽었습니다.' : '아직 도착한 알림이 없습니다.',
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _NotificationRow extends StatelessWidget {
  const _NotificationRow({
    required this.item,
    required this.canOpen,
    required this.busy,
    required this.read,
    required this.open,
  });
  final _Entry item;
  final bool canOpen, busy;
  final VoidCallback read, open;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context),
        seen = item['read'] == true,
        date = _date(item['at']);
    final status = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 5,
      children: [
        Icon(
          seen ? Icons.drafts_outlined : Icons.mark_email_unread_outlined,
          size: 16,
          color: seen
              ? theme.colorScheme.onSurfaceVariant
              : theme.colorScheme.primary,
        ),
        Text(
          seen ? '읽음' : '읽지 않음',
          style: theme.textTheme.labelMedium?.copyWith(
            color: seen
                ? theme.colorScheme.onSurfaceVariant
                : theme.colorScheme.primary,
            fontWeight: seen ? FontWeight.w500 : FontWeight.w700,
          ),
        ),
      ],
    );
    final stamp = Text(
      date,
      style: theme.textTheme.labelMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${item['title'] ?? ''}',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: seen ? FontWeight.w500 : FontWeight.w700,
            height: 1.45,
          ),
        ),
        if ('${item['body'] ?? ''}'.isNotEmpty) ...[
          const SizedBox(height: 5),
          Text(
            '${item['body']}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.55,
            ),
          ),
        ],
        if (canOpen || !seen)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 2,
              children: [
                if (canOpen)
                  TextButton.icon(
                    onPressed: busy ? null : open,
                    icon: const Icon(Icons.arrow_forward, size: 16),
                    label: const Text('관련 화면 열기'),
                  ),
                if (!seen)
                  TextButton(
                    onPressed: busy ? null : read,
                    child: const Text('읽음 처리'),
                  ),
              ],
            ),
          ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      child: LayoutBuilder(
        builder: (context, bounds) {
          if (bounds.maxWidth >= 580) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 108,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      status,
                      if (date.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        stamp,
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(child: content),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: [status, if (date.isNotEmpty) stamp],
              ),
              const SizedBox(height: 9),
              content,
            ],
          );
        },
      ),
    );
  }
}
