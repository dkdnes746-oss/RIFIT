import 'package:material_ui/material_ui.dart';

import '../data/buyer_rfp_record.dart' show newRfpId;
import '../data/dart_company_profile.dart' show dartRows;
import '../data/models.dart';
import '../data/workspace_preview_storage.dart';
import 'app.dart' show PageHeading, PageSurface, Panel, StatusLabel;

class WorkspaceCommunity extends StatefulWidget {
  const WorkspaceCommunity({
    super.key,
    required this.role,
    required this.storage,
  });

  final CompanyRole role;
  final WorkspacePreviewStorage storage;

  @override
  State<WorkspaceCommunity> createState() => _WorkspaceCommunityState();
}

class _WorkspaceCommunityState extends State<WorkspaceCommunity> {
  List<Json>? _posts;
  String? _selected;
  String? _error;
  bool _busy = false;
  final _comment = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await widget.storage.read('community');
      if (mounted)
        setState(() {
          _posts = dartRows(data['posts']);
          _error = null;
        });
    } catch (_) {
      if (mounted) setState(() => _error = '게시글을 불러오지 못했습니다.');
    }
  }

  Future<void> _write(List<Json> next, VoidCallback onSaved) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.storage.write('community', {'posts': next});
      if (mounted)
        setState(() {
          _posts = next;
          onSaved();
        });
    } catch (_) {
      if (mounted) setState(() => _error = '게시글을 저장하지 못했습니다. 다시 시도하세요.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _compose() async {
    final draft = await showDialog<({String title, String body})>(
      context: context,
      builder: (context) => const _CommunityDraft(),
    );
    if (draft == null || !mounted) return;
    final id = newRfpId();
    await _write([
      {'id': id, 'title': draft.title, 'body': draft.body, 'comments': []},
      ..._posts!,
    ], () => _selected = id);
  }

  Future<void> _addComment(Json post) async {
    final text = _comment.text.trim();
    if (text.isEmpty) return;
    await _write([
      for (final row in _posts!)
        if (row['id'] == post['id'])
          {
            ...row,
            'comments': [...(row['comments'] as List? ?? const []), text],
          }
        else
          row,
    ], _comment.clear);
  }

  @override
  Widget build(BuildContext context) {
    final roleName = widget.role == CompanyRole.buyer ? '사용기업' : '공급기업';
    final post = _posts?.where((row) => row['id'] == _selected).firstOrNull;
    return PageSurface(
      children: [
        PageHeading('$roleName 커뮤니티', '같은 역할의 실무 질문과 사례를 읽고 작성하세요.'),
        Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('체험용 · 이 브라우저에 저장됩니다.'),
                  if (_error case final message?) ...[
                    Text(message),
                    if (_posts == null)
                      TextButton(
                        onPressed: _load,
                        child: const Text('다시 불러오기'),
                      ),
                  ],
                  if (_posts == null && _error == null)
                    const LinearProgressIndicator()
                  else if (_posts case final posts?)
                    if (post == null) ...[
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton(
                          onPressed: _busy ? null : _compose,
                          child: const Text('글쓰기'),
                        ),
                      ),
                      if (posts.isEmpty) const Text('아직 등록된 게시글이 없습니다.'),
                      for (final row in posts) ...[
                        const Divider(),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(row['title'] as String),
                          subtitle: Text(
                            '댓글 ${(row['comments'] as List? ?? const []).length}개',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => setState(() {
                            _selected = row['id'] as String;
                            _comment.clear();
                          }),
                        ),
                      ],
                    ] else ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: _busy
                              ? null
                              : () => setState(() {
                                  _selected = null;
                                  _comment.clear();
                                }),
                          child: const Text('게시글 목록으로'),
                        ),
                      ),
                      Text(
                        post['title'] as String,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      SelectableText(post['body'] as String),
                      const Divider(height: 32),
                      Text(
                        '댓글',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      for (final reply
                          in (post['comments'] as List? ?? const [])
                              .whereType<String>())
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Text(reply),
                        ),
                      TextField(
                        key: const ValueKey('community-comment'),
                        controller: _comment,
                        minLines: 2,
                        maxLines: 4,
                        maxLength: 600,
                        enabled: !_busy,
                        decoration: const InputDecoration(labelText: '댓글 내용'),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton(
                          onPressed: _busy ? null : () => _addComment(post),
                          child: const Text('댓글 등록'),
                        ),
                      ),
                    ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CommunityDraft extends StatefulWidget {
  const _CommunityDraft();

  @override
  State<_CommunityDraft> createState() => _CommunityDraftState();
}

class _CommunityDraftState extends State<_CommunityDraft> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _body = TextEditingController();

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  String? _required(String? value) =>
      value?.trim().isNotEmpty == true ? null : '내용을 입력하세요.';

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('글쓰기'),
    content: SizedBox(
      width: 540,
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            children: [
              TextFormField(
                controller: _title,
                maxLength: 100,
                decoration: const InputDecoration(labelText: '게시글 제목'),
                validator: _required,
              ),
              TextFormField(
                controller: _body,
                maxLength: 4000,
                minLines: 5,
                maxLines: 12,
                decoration: const InputDecoration(labelText: '게시글 본문'),
                validator: _required,
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('취소'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop(context, (
              title: _title.text.trim(),
              body: _body.text.trim(),
            ));
          }
        },
        child: const Text('게시글 등록'),
      ),
    ],
  );
}

const _contracts = [
  (
    id: 'completed-logistics',
    company: '샘플 물류 A',
    work: '물류센터 운영 지원',
    completed: true,
  ),
  (
    id: 'waiting-logistics',
    company: '샘플 물류 B',
    work: '유통센터 출고 운영',
    completed: false,
  ),
];

class WorkspaceContractReviews extends StatefulWidget {
  const WorkspaceContractReviews({super.key, required this.storage});
  final WorkspacePreviewStorage storage;

  @override
  State<WorkspaceContractReviews> createState() =>
      _WorkspaceContractReviewsState();
}

class _WorkspaceContractReviewsState extends State<WorkspaceContractReviews> {
  Json? _reviews;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final result = await widget.storage.read('reviews');
      if (mounted)
        setState(() {
          _reviews = result;
          _error = null;
        });
    } catch (_) {
      if (mounted) setState(() => _error = '저장된 후기를 불러오지 못했습니다.');
    }
  }

  Future<void> _edit(String id, String company) async {
    if (_saving ||
        _reviews == null ||
        !_contracts.any((row) => row.id == id && row.completed))
      return;
    final saved = _reviews![id] as Map?;
    final review = await showDialog<Json>(
      context: context,
      builder: (context) => _ReviewDialog(company: company, saved: saved),
    );
    if (review == null || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final updated = {..._reviews!, id: review};
      await widget.storage.write('reviews', updated);
      if (mounted) setState(() => _reviews = updated);
    } catch (_) {
      if (mounted) setState(() => _error = '후기를 저장하지 못했습니다. 다시 시도하세요.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PageSurface(
    children: [
      const PageHeading('계약·후기', '계약 상태를 확인하고 완료된 운영사에 후기를 남기세요.'),
      const Text('체험용 계약 · 후기는 이 브라우저에 저장됩니다.'),
      const SizedBox(height: 12),
      if (_error case final message?) ...[
        Text(message),
        if (_reviews == null)
          TextButton(onPressed: _load, child: const Text('다시 불러오기')),
      ],
      if (_reviews == null && _error == null) const LinearProgressIndicator(),
      for (final contract in _contracts) ...[
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StatusLabel(contract.completed ? '계약 완료' : '계약 대기'),
              const SizedBox(height: 6),
              Text(
                contract.company,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(contract.work),
              if (_reviews?[contract.id] case final Map review)
                Text('평점 ${review['rating']}점 · ${review['body']}'),
              if (contract.completed)
                TextButton(
                  onPressed: _reviews == null || _saving
                      ? null
                      : () => _edit(contract.id, contract.company),
                  child: Text(
                    _reviews?[contract.id] == null ? '후기 작성' : '후기 수정',
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
    ],
  );
}

class _ReviewDialog extends StatefulWidget {
  const _ReviewDialog({required this.company, this.saved});
  final String company;
  final Map? saved;

  @override
  State<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<_ReviewDialog> {
  final _form = GlobalKey<FormState>();
  late final _body = TextEditingController(
    text: widget.saved?['body'] as String?,
  );
  late int? _rating = widget.saved?['rating'] as int?;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('${widget.company} 후기'),
    content: SizedBox(
      width: 470,
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            children: [
              DropdownButtonFormField<int>(
                initialValue: _rating,
                decoration: const InputDecoration(labelText: '평점'),
                items: [
                  for (var rating = 1; rating <= 5; rating++)
                    DropdownMenuItem(value: rating, child: Text('$rating점')),
                ],
                onChanged: (value) => _rating = value,
                validator: (value) =>
                    value == null ? '1~5점 중 하나를 선택하세요.' : null,
              ),
              TextFormField(
                controller: _body,
                minLines: 3,
                maxLines: 8,
                maxLength: 1000,
                decoration: const InputDecoration(labelText: '후기 내용'),
                validator: (value) =>
                    value?.trim().isNotEmpty == true ? null : '후기를 입력하세요.',
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('취소'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop<Json>(context, {
              'rating': _rating,
              'body': _body.text.trim(),
            });
          }
        },
        child: const Text('후기 저장'),
      ),
    ],
  );
}
