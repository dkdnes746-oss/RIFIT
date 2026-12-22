import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../company_summary/buyer_company_catalog.dart' show RevenueField;
import '../data/buyer_qa.dart';
import '../data/models.dart' show Json, WorkspaceException;
import 'app.dart' show PageSurface;

const _sage = Color(0xFFE8F1E9);
const _ink = Color(0xFF294737);
const _rule = Color(0xFFE1E4DC);
const _privacy = '고객사·업체 실명, 개인정보, 계약 금액 등 비공개 정보는 올리지 마세요';

String _date(int milliseconds) {
  final date = DateTime.fromMillisecondsSinceEpoch(
    milliseconds,
    isUtc: true,
  ).add(const Duration(hours: 9));
  return '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';
}

String _byline(String name, int? createdAt) => [
  if (name.isNotEmpty) name,
  if (createdAt != null) _date(createdAt),
].join(' · ');

String _message(Object error, String fallback) =>
    error is WorkspaceException ? error.message : fallback;

class BuyerQaView extends StatelessWidget {
  const BuyerQaView({
    super.key,
    required this.store,
    required this.location,
    required this.contractReviewsPath,
    this.onSignIn,
  }) : vendorPreview = false;

  const BuyerQaView.vendorPreview({
    super.key,
    required this.store,
    required this.location,
  }) : vendorPreview = true,
       contractReviewsPath = null,
       onSignIn = null;

  static const title = 'Q&A Community';
  final BuyerQaStore store;
  final Uri location;
  final bool vendorPreview;
  final String? contractReviewsPath;
  final VoidCallback? onSignIn;

  @override
  Widget build(BuildContext context) {
    final filter = BuyerQaFilter.fromUri(
      location,
      path: vendorPreview ? location.path : buyerQaPath,
      publicPreview: vendorPreview,
      topics: store.topics,
    );
    final id = location.queryParameters['question'];
    final readOnly = onSignIn != null;
    return ColoredBox(
      color: Colors.white,
      child: id == null
          ? _QuestionList(
              key: ValueKey((readOnly, filter.location())),
              store: store,
              filter: filter,
              contractReviewsPath: contractReviewsPath,
              onSignIn: onSignIn,
              vendorPreview: vendorPreview,
            )
          : _QuestionDetail(
              key: ValueKey((readOnly, id)),
              id: id,
              store: store,
              filter: filter,
              contractReviewsPath: contractReviewsPath,
              onSignIn: onSignIn,
              vendorPreview: vendorPreview,
            ),
    );
  }
}

class _QuestionList extends StatefulWidget {
  const _QuestionList({
    super.key,
    required this.store,
    required this.filter,
    required this.contractReviewsPath,
    required this.onSignIn,
    required this.vendorPreview,
  });
  final BuyerQaStore store;
  final BuyerQaFilter filter;
  final bool vendorPreview;
  final String? contractReviewsPath;
  final VoidCallback? onSignIn;

  @override
  State<_QuestionList> createState() => _QuestionListState();
}

class _QuestionListState extends State<_QuestionList> {
  late final _search = TextEditingController(text: widget.filter.title);
  final _rows = <BuyerQaQuestion>[];
  Json? _next;
  bool _loading = false;
  bool _loaded = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      var page = await widget.store.list(widget.filter, cursor: _next);
      while (mounted && page.rows.isEmpty && page.next != null) {
        page = await widget.store.list(widget.filter, cursor: page.next);
      }
      if (!mounted) return;
      setState(() {
        _rows.addAll(page.rows);
        _next = page.next;
        _loaded = true;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _message(error, '질문 목록을 불러오지 못했습니다.');
        _loading = false;
      });
    }
  }

  void _filter({QaTopic? topic, required BuyerQaStatus status}) {
    context.go(
      BuyerQaFilter(
        title: _search.text,
        path: widget.filter.path,
        publicPreview: widget.filter.publicPreview,
        topic: topic,
        status: status,
      ).location().toString(),
    );
  }

  Future<void> _compose() async {
    final id = await _editQuestion(
      context,
      widget.store,
      widget.contractReviewsPath,
      vendorPreview: widget.vendorPreview,
    );
    if (id != null && mounted) {
      context.go(widget.filter.location(questionId: id).toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final filter = widget.filter;
    final signIn = widget.onSignIn;
    void search() => _filter(topic: filter.topic, status: filter.status);
    return PageSurface(
      scrollId: 'buyer-qa-${filter.location()}',
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final heading = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.vendorPreview ? 'Community Q&A' : BuyerQaView.title,
                  style: Theme.of(context).textTheme.headlineMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                if (widget.vendorPreview) ...[
                  const Text('공급기업끼리 입찰과 운영 경험을 나누세요.'),
                  const SizedBox(height: 6),
                  const Text('체험용 · 이 브라우저에 저장됩니다.'),
                ] else
                  const Text('BPO 도입과 운영, 다른 담당자는 어떻게 하고 있을까요?'),
                if (signIn != null) ...[
                  const SizedBox(height: 6),
                  const Text('예시 콘텐츠 · 로그인 없이 읽을 수 있습니다.'),
                ],
              ],
            );
            final action = signIn == null
                ? FilledButton.icon(
                    onPressed: _compose,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('질문하기'),
                  )
                : OutlinedButton(
                    onPressed: signIn,
                    child: const Text('Google로 로그인'),
                  );
            return constraints.maxWidth >= 575
                ? Row(
                    children: [
                      Expanded(child: heading),
                      const SizedBox(width: 16),
                      action,
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [heading, const SizedBox(height: 14), action],
                  );
          },
        ),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            final stacked = constraints.maxWidth < 520;
            return Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: stacked ? constraints.maxWidth : 280,
                  child: TextField(
                    controller: _search,
                    maxLength: 90,
                    onSubmitted: (_) => search(),
                    decoration: InputDecoration(
                      counterText: '',
                      labelText: '제목 검색',
                      suffixIcon: IconButton(
                        onPressed: search,
                        tooltip: '검색',
                        icon: const Icon(Icons.search),
                      ),
                    ),
                  ),
                ),
                if (!widget.vendorPreview)
                  SizedBox(
                    width: stacked ? constraints.maxWidth : 200,
                    child: _topicPicker(
                      value: filter.topic,
                      topics: widget.store.topics,
                      onChanged: (value) =>
                          _filter(topic: value, status: filter.status),
                      includeAll: true,
                      key: ValueKey(('topic', filter.topic)),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        if (widget.vendorPreview) ...[
          Semantics(
            label: '카테고리',
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final topic in [null, ...widget.store.topics])
                  ChoiceChip(
                    label: Text(topic?.label ?? '전체 주제'),
                    selected: filter.topic == topic,
                    selectedColor: _sage,
                    onSelected: (_) =>
                        _filter(topic: topic, status: filter.status),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final status in BuyerQaStatus.values)
              ChoiceChip(
                label: Text(status.label),
                selected: filter.status == status,
                selectedColor: _sage,
                onSelected: (_) => _filter(topic: filter.topic, status: status),
              ),
          ],
        ),
        const SizedBox(height: 14),
        const Divider(height: 1, color: _rule),
        for (final row in _rows) ...[
          _QuestionRow(
            row: row,
            onTap: () =>
                context.go(filter.location(questionId: row.id).toString()),
          ),
          const Divider(height: 1, color: _rule),
        ],
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 22),
            child: LinearProgressIndicator(),
          )
        else if (_error != null)
          _LoadError(text: _error!, retry: _load)
        else if (_loaded && _rows.isEmpty && _next == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 36),
            child: Column(
              children: [
                Text(filter.active ? '조건에 맞는 질문이 없습니다' : '아직 등록된 질문이 없습니다'),
                const SizedBox(height: 8),
                if (filter.active || signIn == null)
                  TextButton(
                    onPressed: filter.active
                        ? () => context.go(
                            BuyerQaFilter(
                              path: filter.path,
                              publicPreview: filter.publicPreview,
                            ).location().toString(),
                          )
                        : _compose,
                    child: Text(filter.active ? '필터 초기화' : '첫 질문 작성하기'),
                  ),
              ],
            ),
          )
        else if (_next != null)
          Align(
            alignment: Alignment.center,
            child: TextButton(onPressed: _load, child: const Text('질문 더 보기')),
          ),
      ],
    );
  }
}

class _QuestionRow extends StatelessWidget {
  const _QuestionRow({required this.row, required this.onTap});
  final BuyerQaQuestion row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 4),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    row.title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 7),
                  _Tags(
                    field: row.field,
                    topic: row.topic,
                    isExample: row.isExample,
                  ),
                  if (_byline(row.nickname, row.createdAt).isNotEmpty) ...[
                    const SizedBox(height: 7),
                    Text(
                      _byline(row.nickname, row.createdAt),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '답변 ${row.replyCount}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const Icon(Icons.chevron_right, size: 16),
          ],
        ),
      ),
    ),
  );
}

class _QuestionDetail extends StatefulWidget {
  const _QuestionDetail({
    super.key,
    required this.id,
    required this.store,
    required this.filter,
    required this.contractReviewsPath,
    required this.onSignIn,
    required this.vendorPreview,
  });
  final String id;
  final BuyerQaStore store;
  final BuyerQaFilter filter;
  final bool vendorPreview;
  final String? contractReviewsPath;
  final VoidCallback? onSignIn;

  @override
  State<_QuestionDetail> createState() => _QuestionDetailState();
}

class _QuestionDetailState extends State<_QuestionDetail> {
  final _answer = TextEditingController();
  final _answerFocus = FocusNode();
  final _replies = <BuyerQaReply>[];
  BuyerQaQuestion? _question;
  BuyerQaReply? _editing;
  Json? _next;
  String _replyId = newBuyerQaId();
  bool _loading = false;
  bool _saving = false;
  bool _loadMore = false;
  String? _readError;
  String? _writeError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _answer.dispose();
    _answerFocus.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _loadMore = more;
      _readError = null;
    });
    try {
      final thread = await widget.store.thread(
        widget.id,
        cursor: more ? _next : null,
      );
      if (!mounted) return;
      setState(() {
        _question = thread.question;
        if (!more) _replies.clear();
        _replies.addAll(thread.replies);
        _next = thread.next;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _readError = _message(error, '질문과 답변을 불러오지 못했습니다.');
        _loading = false;
      });
    }
  }

  Future<void> _edit(BuyerQaQuestion question) async {
    if (await _editQuestion(
              context,
              widget.store,
              widget.contractReviewsPath,
              vendorPreview: widget.vendorPreview,
              existing: question,
            ) !=
            null &&
        mounted) {
      await _load();
    }
  }

  void _back() => context.go(widget.filter.location().toString());

  Future<void> _remove({BuyerQaReply? reply}) async {
    if (_saving) return;
    final label = reply == null ? '질문' : '답변';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$label 삭제'),
        content: Text(
          reply == null ? '질문을 삭제하면 달린 답변도 이 글에서 보이지 않습니다.' : '이 답변을 삭제할까요?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('삭제'),
          ),
        ],
      ),
    );
    if (!mounted || confirm != true || _saving) return;
    setState(() {
      _saving = true;
      _writeError = null;
    });
    try {
      await widget.store.remove(
        widget.id,
        reply?.version ?? _question!.version,
        replyId: reply?.id,
      );
      if (!mounted) return;
      if (reply == null) {
        _back();
        return;
      }
      if (_editing?.id == reply.id) _cancelEdit();
      await _load();
    } catch (error) {
      if (mounted) {
        setState(() => _writeError = _message(error, '$label 삭제에 실패했습니다.'));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _cancelEdit() {
    setState(() {
      _editing = null;
      _answer.clear();
      _writeError = null;
    });
  }

  Future<void> _submit() async {
    if (_saving) return;
    final text = _answer.text.trim();
    if (text.isEmpty) {
      setState(() => _writeError = '답변을 입력해 주세요.');
      _answerFocus.requestFocus();
      return;
    }
    final editing = _editing;
    setState(() {
      _saving = true;
      _writeError = null;
    });
    try {
      await widget.store.saveReply(
        widget.id,
        editing?.id ?? _replyId,
        text,
        version: editing?.version,
      );
      if (!mounted) return;
      _cancelEdit();
      _replyId = newBuyerQaId();
      await _load();
    } catch (error) {
      if (mounted) {
        setState(
          () => _writeError = _message(error, '답변을 저장하지 못했습니다. 다시 시도해 주세요.'),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final question = _question;
    final signIn = widget.onSignIn;
    final typography = Theme.of(context).textTheme;
    return PageSurface(
      scrollId: 'buyer-qa-thread-${widget.id}',
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _back,
            icon: const Icon(Icons.arrow_back, size: 18),
            label: const Text('질문 목록'),
          ),
        ),
        if (question != null) ...[
          const SizedBox(height: 14),
          Text(
            question.title,
            style: typography.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          _Tags(
            field: question.field,
            topic: question.topic,
            isExample: question.isExample,
          ),
          const SizedBox(height: 8),
          if (signIn != null) const Text('예시 콘텐츠'),
          if (_byline(question.nickname, question.createdAt).isNotEmpty)
            Text(
              _byline(question.nickname, question.createdAt),
              style: typography.bodySmall,
            ),
          if (signIn == null && question.canEdit)
            Wrap(
              children: [
                TextButton(
                  onPressed: _saving ? null : () => _edit(question),
                  child: const Text('질문 수정'),
                ),
                TextButton(
                  onPressed: _saving ? null : () => _remove(),
                  child: const Text('질문 삭제'),
                ),
              ],
            ),
          const SizedBox(height: 16),
          if (!widget.vendorPreview)
            _Section(label: '현장 상황', body: question.situation),
          _Section(
            label: widget.vendorPreview ? '본문' : '궁금한 점',
            body: question.question,
          ),
          const Divider(color: _rule, height: 26),
          Text('답변 ${question.replyCount}', style: typography.titleLarge),
          if (question.replyCount == 0)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Text('아직 등록된 답변이 없습니다.'),
            ),
          for (final reply in _replies) ...[
            const Divider(color: _rule),
            if (_byline(reply.nickname, reply.createdAt).isNotEmpty) ...[
              Text(
                _byline(reply.nickname, reply.createdAt),
                style: typography.bodySmall,
              ),
              const SizedBox(height: 6),
            ],
            SelectableText(reply.text, style: const TextStyle(height: 1.55)),
            if (signIn == null && reply.canEdit)
              Wrap(
                children: [
                  TextButton(
                    onPressed: _saving
                        ? null
                        : () {
                            setState(() {
                              _editing = reply;
                              _writeError = null;
                              _answer.text = reply.text;
                            });
                            _answerFocus.requestFocus();
                          },
                    child: const Text('답변 수정'),
                  ),
                  TextButton(
                    onPressed: _saving ? null : () => _remove(reply: reply),
                    child: const Text('답변 삭제'),
                  ),
                ],
              ),
          ],
          if (_next != null && !_loading && _readError == null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => _load(more: true),
                child: const Text('답변 더 보기'),
              ),
            ),
        ],
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: LinearProgressIndicator(),
          ),
        if (_readError != null)
          _LoadError(
            text: _readError!,
            retry: () => _load(more: _loadMore),
          ),
        if (question != null && signIn != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: signIn,
              child: const Text('Google로 로그인'),
            ),
          ),
        if (question != null && signIn == null && !question.isExample) ...[
          const SizedBox(height: 20),
          Text(
            _editing == null ? '답변 작성' : '답변 수정',
            style: typography.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          _WritingGuide(
            showReview: !widget.vendorPreview,
            onReview: widget.contractReviewsPath == null
                ? null
                : () => context.go(widget.contractReviewsPath!),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _answer,
            focusNode: _answerFocus,
            readOnly: _saving,
            minLines: 3,
            maxLines: 7,
            maxLength: widget.vendorPreview ? 600 : 1800,
            decoration: const InputDecoration(
              labelText: '답변 내용',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
          if (_writeError != null)
            Text(
              _writeError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              spacing: 8,
              children: [
                if (_editing != null)
                  TextButton(
                    onPressed: _saving ? null : _cancelEdit,
                    child: const Text('수정 취소'),
                  ),
                OutlinedButton(
                  onPressed: _saving || _loading ? null : _submit,
                  child: Text(
                    _saving
                        ? '저장 중'
                        : _editing == null
                        ? '답변 등록'
                        : '수정 저장',
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

Future<String?> _editQuestion(
  BuildContext context,
  BuyerQaStore store,
  String? contractReviewsPath, {
  required bool vendorPreview,
  BuyerQaQuestion? existing,
}) async {
  final router = GoRouter.of(context);
  final result = await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _QuestionForm(
      store: store,
      existing: existing,
      vendorPreview: vendorPreview,
    ),
  );
  if (result == _reviewResult && contractReviewsPath != null) {
    if (context.mounted) router.go(contractReviewsPath);
    return null;
  }
  return result;
}

const _reviewResult = '/contracts';

class _QuestionForm extends StatefulWidget {
  const _QuestionForm({
    required this.store,
    required this.existing,
    required this.vendorPreview,
  });
  final BuyerQaStore store;
  final bool vendorPreview;
  final BuyerQaQuestion? existing;

  @override
  State<_QuestionForm> createState() => _QuestionFormState();
}

class _QuestionFormState extends State<_QuestionForm> {
  final _form = GlobalKey<FormState>();
  late final _id = widget.existing?.id ?? newBuyerQaId();
  late final _title = TextEditingController(text: widget.existing?.title);
  late final _situation = TextEditingController(
    text: widget.existing?.situation,
  );
  late final _question = TextEditingController(text: widget.existing?.question);
  late RevenueField? _field = widget.existing?.field;
  late QaTopic? _topic = widget.existing?.topic;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _situation.dispose();
    _question.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.store.saveQuestion(
        _id,
        version: widget.existing?.version,
        draft: {
          if (!widget.vendorPreview) 'field': _field!.name,
          'topic': _topic!.key,
          'title': _title.text.trim(),
          'situation': _situation.text.trim(),
          'question': _question.text.trim(),
        },
      );
      if (mounted) Navigator.of(context).pop(_id);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = _message(error, '질문을 저장하지 못했습니다. 다시 시도해 주세요.');
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      scrollable: true,
      title: Text(widget.existing == null ? '질문하기' : '질문 수정'),
      content: SizedBox(
        width: 520,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _WritingGuide(
                showReview: !widget.vendorPreview,
                onReview: _saving || widget.vendorPreview
                    ? null
                    : () => Navigator.of(context).pop(_reviewResult),
              ),
              const SizedBox(height: 10),
              if (!widget.vendorPreview) ...[
                _fieldPicker(
                  value: _field,
                  onChanged: _saving ? null : (value) => _field = value,
                ),
                const SizedBox(height: 12),
              ],
              _topicPicker(
                value: _topic,
                topics: widget.store.topics,
                onChanged: _saving ? null : (value) => _topic = value,
              ),
              const SizedBox(height: 12),
              _input(
                _title,
                '제목',
                maxLength: widget.vendorPreview ? 100 : 90,
                hint: widget.vendorPreview
                    ? null
                    : '컨택센터를 위탁할 때 야간 운영 품질은 어떤 지표로 보세요?',
              ),
              const SizedBox(height: 8),
              if (!widget.vendorPreview) ...[
                _input(_situation, '현장 상황', maxLength: 1800, lines: 3),
                const SizedBox(height: 8),
              ],
              _input(
                _question,
                widget.vendorPreview ? '게시글 본문' : '궁금한 점',
                maxLength: widget.vendorPreview ? 4000 : 1800,
                lines: 3,
              ),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? '저장 중' : '등록'),
        ),
      ],
    ),
  );

  Widget _input(
    TextEditingController controller,
    String label, {
    required int maxLength,
    String? hint,
    int lines = 1,
  }) => TextFormField(
    controller: controller,
    minLines: lines,
    maxLines: lines == 1 ? 2 : 6,
    maxLength: maxLength,
    readOnly: _saving,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      hintMaxLines: 2,
      alignLabelWithHint: true,
      border: const OutlineInputBorder(),
    ),
    validator: (value) =>
        (value ?? '').trim().isEmpty ? '$label 항목을 입력해 주세요.' : null,
  );
}

Widget _fieldPicker({
  required RevenueField? value,
  required ValueChanged<RevenueField?>? onChanged,
}) => DropdownButtonFormField<RevenueField>(
  initialValue: value,
  isExpanded: true,
  decoration: const InputDecoration(labelText: '업무 분야'),
  items: [
    for (final field in buyerQaFields)
      DropdownMenuItem(value: field, child: Text(field.label)),
  ],
  onChanged: onChanged,
  validator: (value) => value == null ? '업무 분야를 선택해 주세요.' : null,
);

Widget _topicPicker({
  Key? key,
  required QaTopic? value,
  required List<QaTopic> topics,
  required ValueChanged<QaTopic?>? onChanged,
  bool includeAll = false,
}) => DropdownButtonFormField<QaTopic>(
  key: key,
  initialValue: value,
  isExpanded: true,
  hint: includeAll ? const Text('전체 주제') : null,
  decoration: const InputDecoration(labelText: '주제'),
  items: [
    if (includeAll) const DropdownMenuItem(child: Text('전체 주제')),
    for (final topic in topics)
      DropdownMenuItem(value: topic, child: Text(topic.label)),
  ],
  onChanged: onChanged,
  validator: includeAll
      ? null
      : (value) => value == null ? '주제를 선택해 주세요.' : null,
);

class _Tags extends StatelessWidget {
  const _Tags({
    required this.field,
    required this.topic,
    this.isExample = false,
  });
  final RevenueField? field;
  final QaTopic topic;
  final bool isExample;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 5,
    children: [
      for (final label in [
        if (field != null) field!.label,
        topic.label,
        if (isExample) "예시",
      ])
        DecoratedBox(
          decoration: BoxDecoration(
            color: _sage,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: _ink,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
    ],
  );
}

class _Section extends StatelessWidget {
  const _Section({required this.label, required this.body});
  final String label;
  final String body;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        SelectableText(body, style: const TextStyle(height: 1.6)),
      ],
    ),
  );
}

class _WritingGuide extends StatelessWidget {
  const _WritingGuide({required this.onReview, this.showReview = true});
  final VoidCallback? onReview;
  final bool showReview;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(_privacy),
      if (showReview)
        TextButton(
          onPressed: onReview,
          child: const Text('업체 평가를 남기려면 계약후기 보기'),
        ),
    ],
  );
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.text, required this.retry});
  final String text;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Wrap(
      spacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(text),
        TextButton(onPressed: retry, child: const Text('다시 불러오기')),
      ],
    ),
  );
}
