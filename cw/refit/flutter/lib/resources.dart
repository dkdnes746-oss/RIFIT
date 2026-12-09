import 'dart:math' show Random;
import 'package:flutter/material.dart';
import 'files.dart';
import 'workspace.dart';

typedef _Entry = Map<String, dynamic>;
const _templates = [
  (
    '입찰 참여 체크리스트',
    'RIFIT 입찰 참여 체크리스트\n[ ] 공고와 참가 자격 확인\n[ ] 제출 기한 및 서류 목록 확인\n[ ] 운영 인력과 일정 확인\n[ ] 견적과 첨부 서류 검토\n',
  ),
  (
    'BPO 제안서 기본 양식',
    'RIFIT BPO 제안서 기본 양식\n\n1. 제안 기업 및 담당 부서\n2. 과업 이해 및 업무 범위\n3. 운영 인력과 교대 계획\n4. 안전 및 품질 관리\n5. 운영 일정과 견적\n6. 유사 사업 운영 실적\n',
  ),
];
const _articles = [
  (
    '운영 이슈',
    '성수기 물류 인력, 입찰 전에 확인할 항목',
    '추가 교대 가능 여부와 현장 관리자 배치를 과업 범위에 명시합니다. 지원 인력이 투입되는 시점과 안전교육 책임도 사전에 맞춰두면 운영 계획을 비교하기 쉽습니다.',
  ),
  (
    '정책 읽기',
    '도급과 파견을 검토할 때 확인할 자료',
    '계약 형태에 따라 확인해야 할 기준이 달라질 수 있습니다. 입찰 조건을 정하기 전 관련 법령 원문과 관계기관의 최신 안내를 확인해 보세요.',
  ),
];

enum _Tab {
  library('자료실'),
  community('커뮤니티'),
  support('고객문의');

  const _Tab(this.label);
  final String label;
  static _Tab parse(String text) =>
      values.where((t) => t.label == text || t.name == text).firstOrNull ??
      _Tab.library;
}

class ResourcesPage extends StatefulWidget {
  const ResourcesPage({
    super.key,
    required this.workspace,
    this.initialTab = '자료실',
  });
  final Workspace workspace;
  final String initialTab;
  @override
  State<ResourcesPage> createState() => _ResourcesPageState();
}

class _ResourcesPageState extends State<ResourcesPage> {
  late _Tab tab = _Tab.parse(widget.initialTab);
  @override
  void didUpdateWidget(ResourcesPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab ||
        oldWidget.workspace != widget.workspace) {
      tab = _Tab.parse(widget.initialTab);
    }
  }

  @override
  Widget build(BuildContext context) {
    final work = widget.workspace;
    final role = work.role == 'buyer' ? '사용기업' : '운영기업';
    final heading = switch (tab) {
      _Tab.library => '아웃소싱 자료실',
      _Tab.community => '$role 커뮤니티',
      _Tab.support => '고객문의',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          heading,
          style: Theme.of(
            context,
          ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        Text(switch (tab) {
          _Tab.library => '입찰 준비에 활용할 실무 양식과 이슈·정책 자료를 확인하세요.',
          _Tab.community => '같은 역할의 기업 담당자들과 입찰·아웃소싱 업무 경험을 나누세요.',
          _Tab.support => '문의 내용과 접수 이력은 소속 기업에서 확인할 수 있습니다.',
        }),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 5,
          children: [
            for (final option in _Tab.values)
              ChoiceChip(
                label: Text(option.label),
                selected: tab == option,
                onSelected: (_) => setState(() => tab = option),
              ),
          ],
        ),
        const SizedBox(height: 22),
        if (tab == _Tab.library)
          const _Library()
        else
          _Feed(
            key: ValueKey((tab, work)),
            workspace: work,
            tickets: tab == _Tab.support,
          ),
      ],
    );
  }
}

class _Library extends StatelessWidget {
  const _Library();
  @override
  Widget build(BuildContext context) {
    final heading = Theme.of(
      context,
    ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('실무 양식', style: heading),
        for (final doc in _templates)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.description_outlined),
            title: Text(doc.$1),
            subtitle: const Text('TXT 양식'),
            trailing: IconButton(
              tooltip: '${doc.$1} 다운로드',
              icon: const Icon(Icons.download_outlined),
              onPressed: () {
                try {
                  saveText('${doc.$1}.txt', doc.$2);
                } catch (e) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text(e.toString())));
                }
              },
            ),
          ),
        const SizedBox(height: 18),
        Text('이슈·정책', style: heading),
        for (final item in _articles)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 16),
            title: Text(item.$2),
            subtitle: Text(item.$1),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [Text(item.$3)],
          ),
      ],
    );
  }
}

String _error(Object error) =>
    error.toString().replaceFirst(RegExp(r'^(Bad state|Exception): '), '');
String _date(dynamic value) {
  final at = DateTime.tryParse(
    value?.toString() ?? '',
  )?.toUtc().add(const Duration(hours: 9));
  return at == null
      ? ''
      : '${at.year}.${at.month.toString().padLeft(2, '0')}.${at.day.toString().padLeft(2, '0')}';
}

enum _MessageType {
  post('새 글 작성', '게시글 등록', 1000),
  reply('댓글 작성', '댓글 등록', 350),
  ticket('문의하기', '문의 접수', 600);

  const _MessageType(this.heading, this.submit, this.limit);
  final String heading, submit;
  final int limit;
}

class _Feed extends StatefulWidget {
  const _Feed({
    super.key,
    required this.workspace,
    this.tickets = false,
    this.postId,
    this.onReply,
  });
  final Workspace workspace;
  final bool tickets;
  final String? postId;
  final VoidCallback? onReply;
  @override
  State<_Feed> createState() => _FeedState();
}

class _FeedState extends State<_Feed> {
  final items = <_Entry>[];
  String? cursor, error;
  bool loading = false;
  bool get replies => widget.postId != null;
  _MessageType get type => replies
      ? _MessageType.reply
      : widget.tickets
      ? _MessageType.ticket
      : _MessageType.post;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool more = false}) async {
    if (loading) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final response = await widget.workspace.act(
        'resources.${replies
            ? 'listReplies'
            : widget.tickets
            ? 'myTickets'
            : 'listPosts'}',
        {
          if (widget.postId != null) 'postId': widget.postId,
          if (more) 'after': cursor,
        },
      );
      final list = (response['items'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (mounted) {
        setState(() {
          if (!more) items.clear();
          items.addAll(list);
          cursor = response['nextCursor'] as String?;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = _error(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _compose() async {
    final done = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _MessageForm(
        workspace: widget.workspace,
        type: type,
        postId: widget.postId,
      ),
    );
    if (done != true || !mounted) return;
    if (replies) widget.onReply?.call();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: replies
              ? TextButton.icon(
                  onPressed: loading ? null : _compose,
                  icon: const Icon(Icons.reply_outlined),
                  label: Text(type.heading),
                )
              : FilledButton.icon(
                  onPressed: loading ? null : _compose,
                  icon: Icon(
                    widget.tickets ? Icons.support_agent : Icons.edit_outlined,
                  ),
                  label: Text(type.heading),
                ),
        ),
        const SizedBox(height: 8),
        if (loading) const LinearProgressIndicator(),
        if (error != null)
          Row(
            children: [
              Expanded(
                child: Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
              TextButton(
                onPressed: () =>
                    _load(more: items.isNotEmpty && cursor != null),
                child: const Text('다시 시도'),
              ),
            ],
          ),
        if (!loading && error == null && items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              replies
                  ? '등록된 댓글이 없습니다.'
                  : widget.tickets
                  ? '아직 접수된 문의가 없습니다.'
                  : '아직 등록된 게시글이 없습니다.',
            ),
          ),
        for (final item in items)
          if (replies || widget.tickets) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [
                      if (replies)
                        '${item['author'] ?? ''}'
                      else
                        (item['status'] == 'answered' ? '답변 완료' : '접수'),
                      if (_date(item['createdAt']).isNotEmpty)
                        _date(item['createdAt']),
                    ].join(' · '),
                    style: TextStyle(color: ink),
                  ),
                  const SizedBox(height: 4),
                  Text('${item['body']}'),
                  if (widget.tickets &&
                      (item['answer'] as String?)?.isNotEmpty == true)
                    Text('답변 · ${item['answer']}'),
                ],
              ),
            ),
            const Divider(),
          ] else
            _Post(
              key: ValueKey(item['id']),
              entry: item,
              workspace: widget.workspace,
            ),
        if (cursor != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: loading ? null : () => _load(more: true),
              icon: const Icon(Icons.expand_more),
              label: const Text('더 보기'),
            ),
          ),
      ],
    );
  }
}

class _Post extends StatefulWidget {
  const _Post({super.key, required this.entry, required this.workspace});
  final _Entry entry;
  final Workspace workspace;
  @override
  State<_Post> createState() => _PostState();
}

class _PostState extends State<_Post> {
  bool expanded = false;
  int added = 0;
  @override
  void didUpdateWidget(_Post oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry != widget.entry) added = 0;
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 14),
      onExpansionChanged: (v) => setState(() => expanded = v),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      title: Text('${entry['title']}'),
      subtitle: Text(
        [
          '${entry['author']}',
          if (_date(entry['createdAt']).isNotEmpty) _date(entry['createdAt']),
          '댓글 ${(entry['replyCount'] as int? ?? 0) + added}개',
        ].join(' · '),
      ),
      children: [
        if (expanded) ...[
          Text('${entry['body']}'),
          const SizedBox(height: 8),
          _Feed(
            workspace: widget.workspace,
            postId: entry['id'] as String,
            onReply: () => setState(() => added++),
          ),
        ],
      ],
    );
  }
}

class _MessageForm extends StatefulWidget {
  const _MessageForm({
    required this.workspace,
    required this.type,
    this.postId,
  });
  final Workspace workspace;
  final _MessageType type;
  final String? postId;
  @override
  State<_MessageForm> createState() => _MessageFormState();
}

class _MessageFormState extends State<_MessageForm> {
  final requestId = List.generate(
    20,
    (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  String title = '', body = '';
  String? error;
  bool busy = false;
  Future<void> _submit() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.workspace.act(
        'resources.${switch (widget.type) {
          _MessageType.post => 'createPost',
          _MessageType.reply => 'reply',
          _MessageType.ticket => 'createTicket',
        }}',
        {
          'requestId': requestId,
          'body': body.trim(),
          if (widget.type == _MessageType.post) 'title': title.trim(),
          if (widget.postId != null) 'postId': widget.postId,
        },
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = _error(e);
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      scrollable: true,
      title: Text(widget.type.heading),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.type == _MessageType.post)
              TextField(
                enabled: !busy,
                maxLength: 80,
                onChanged: (s) => setState(() => title = s),
                decoration: const InputDecoration(labelText: '제목'),
              ),
            TextField(
              enabled: !busy,
              maxLength: widget.type.limit,
              minLines: 2,
              maxLines: 5,
              onChanged: (s) => setState(() => body = s),
              decoration: InputDecoration(
                labelText: widget.type == _MessageType.ticket ? '문의 내용' : '내용',
              ),
            ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (busy) const LinearProgressIndicator(),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed:
              busy ||
                  body.trim().isEmpty ||
                  (widget.type == _MessageType.post && title.trim().isEmpty)
              ? null
              : _submit,
          child: Text(widget.type.submit),
        ),
      ],
    ),
  );
}
