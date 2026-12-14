import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import 'workspace_access_view.dart' show RoleLabel;
import 'workspace_community_preview.dart';
import 'workspace_design.dart';

class WorkspaceCommunity extends StatefulWidget {
  const WorkspaceCommunity({super.key, required this.organization});

  final Organization organization;

  @override
  State<WorkspaceCommunity> createState() => _WorkspaceCommunityState();
}

class _WorkspaceCommunityState extends State<WorkspaceCommunity> {
  late final _preview = CommunityPreview(widget.organization.role);
  late var _posts = _preview.read();

  Future<void> _compose({CommunityPost? post}) async {
    await showDialog<void>(
      context: context,
      builder: (context) => _CommunityEditor(
        isComment: post != null,
        onSave: (title, body) {
          final author = widget.organization.name;
          final posts = post == null
              ? _preview.addPost(title: title, author: author, body: body)
              : _preview.addComment(post.id, (author: author, body: body));
          setState(() => _posts = posts);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final roleName = widget.organization.role.title;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 600;
        return SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 16 : 32,
            vertical: compact ? 24 : 36,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 24,
                    runSpacing: 16,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text('$roleName 커뮤니티', style: theme.headlineMedium),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '같은 역할의 기업과 실무 질문과 사례를 나누세요.',
                            style: theme.bodyMedium,
                          ),
                        ],
                      ),
                      FilledButton.icon(
                        onPressed: () => _compose(),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('글쓰기'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('시안에서 작성한 글과 댓글은 이 브라우저에 저장됩니다.', style: theme.bodySmall),
                  const SizedBox(height: 16),
                  for (final post in _posts) ...[
                    _PostTile(
                      key: ValueKey(post.id),
                      post: post,
                      onComment: () => _compose(post: post),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PostTile extends StatelessWidget {
  const _PostTile({super.key, required this.post, required this.onComment});

  final CommunityPost post;
  final VoidCallback onComment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: workspaceLine),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        title: Text(post.title, style: theme.titleMedium),
        subtitle: Text('${post.author} · 댓글 ${post.comments.length}개', style: theme.bodySmall),
        children: [
          Text(post.body, style: theme.bodyMedium),
          const SizedBox(height: 12),
          for (final comment in post.comments)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: workspaceWarm,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(comment.author, style: theme.labelLarge),
                      const SizedBox(height: 4),
                      Text(comment.body, style: theme.bodyMedium),
                    ],
                  ),
                ),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: onComment,
              icon: const Icon(Icons.chat_bubble_outline, size: 16),
              label: const Text('댓글 쓰기'),
            ),
          ),
        ],
      ),
    );
  }
}

class _CommunityEditor extends StatefulWidget {
  const _CommunityEditor({required this.isComment, required this.onSave});

  final bool isComment;
  final void Function(String title, String body) onSave;

  @override
  State<_CommunityEditor> createState() => _CommunityEditorState();
}

class _CommunityEditorState extends State<_CommunityEditor> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _body = TextEditingController();
  var _saveFailed = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    try {
      widget.onSave(_title.text.trim(), _body.text.trim());
      Navigator.of(context).pop();
    } catch (_) {
      setState(() => _saveFailed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isComment = widget.isComment;
    final bodyLabel = isComment ? '댓글 내용' : '내용';
    return AlertDialog(
      constraints: const BoxConstraints(maxWidth: 520),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      scrollable: true,
      title: Text(isComment ? '댓글 쓰기' : '게시글 쓰기'),
      content: SizedBox(
        width: 472,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!isComment) ...[
                TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(labelText: '제목'),
                  maxLength: 100,
                  textInputAction: TextInputAction.next,
                  validator: (value) => value!.trim().isEmpty ? '제목을 입력해 주세요.' : null,
                ),
                const SizedBox(height: 8),
              ],
              TextFormField(
                controller: _body,
                decoration: InputDecoration(labelText: bodyLabel, alignLabelWithHint: true),
                minLines: isComment ? 2 : 4,
                maxLines: isComment ? 4 : 6,
                maxLength: isComment ? 500 : 2000,
                validator: (value) => value!.trim().isEmpty ? '내용을 입력해 주세요.' : null,
              ),
              if (_saveFailed)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    '저장에 실패했습니다. 브라우저의 저장 설정을 확인하고 다시 시도해 주세요.',
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(isComment ? '댓글 등록' : '게시글 등록'),
        ),
      ],
    );
  }
}
