import 'package:material_ui/material_ui.dart';

import '../data/buyer_rfp_record.dart' show newRfpId;
import '../data/dart_company_profile.dart' show dartRows;
import '../data/models.dart';
import '../data/workspace_preview_storage.dart';
import 'app.dart' show PageHeading, PageSurface, Panel;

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
