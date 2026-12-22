import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../company_summary/buyer_company_catalog.dart';
import '../data/buyer_contract_reviews.dart';
import '../data/buyer_rfp_record.dart' show newRfpId;
import '../data/models.dart' show WorkspaceException;
import 'app.dart' show PageSurface, Panel;
import 'browser_back_stub.dart'
    if (dart.library.js_interop) 'browser_back_web.dart';
import 'buyer_workspace_style.dart' show BuyerFocusSurface, buyerSidebarColor;

const _rule = Color(0xFFDBE4EC);
const _reviewLine = Color(0xFFE7E2EC);
const _reviewMuted = Color(0xFF5F596B);

String _foldCompanyName(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'\s+'), '');

class BuyerContractReviewLink extends StatelessWidget {
  const BuyerContractReviewLink({
    super.key,
    required this.supplierId,
    this.field,
    this.supplierName,
    this.showSupplierName = false,
  });

  final String supplierId;
  final RevenueField? field;
  final String? supplierName;
  final bool showSupplierName;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    widthFactor: 1,
    child: TextButton.icon(
      onPressed: () => context.go(
        reviewLocation(supplierId, field, supplierName: supplierName),
      ),
      icon: const Icon(Icons.rate_review_outlined, size: 18),
      label: Text(
        showSupplierName && supplierName != null
            ? '이 기업 계약후기 보기 · $supplierName'
            : '이 기업 계약후기 보기',
      ),
    ),
  );
}

class BuyerContractReviewsView extends StatefulWidget {
  const BuyerContractReviewsView({
    super.key,
    required this.store,
    required this.location,
    required this.buyerName,
    this.industry,
    required this.sample,
  });

  static const title = 'Reviews';
  final ContractReviewStore? store;
  final Uri location;
  final String buyerName;
  final String? industry;
  final bool sample;

  @override
  State<BuyerContractReviewsView> createState() =>
      _BuyerContractReviewsViewState();
}

class _BuyerContractReviewsViewState extends State<BuyerContractReviewsView> {
  final _name = TextEditingController();
  late Future<List<ContractReview>> _reviews;
  Future<List<ReviewSupplier>>? _catalog;
  String? _supplier;
  RevenueField? _field;
  bool _dispatchOnly = false;
  bool _mine = false;
  DialogRoute<void>? _detailRoute;
  String? _visibleDetail;

  @override
  void initState() {
    super.initState();
    _applyLocation();
    _load();
  }

  @override
  void didUpdateWidget(covariant BuyerContractReviewsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.location.queryParameters;
    final next = widget.location.queryParameters;
    if (previous['supplier'] != next['supplier'] ||
        previous['field'] != next['field']) {
      final wasMine = _mine;
      _applyLocation();
      if (wasMine) {
        _reviews = widget.store?.list(mine: false) ?? Future.value([]);
      }
    }
    if (previous['review'] != next['review']) _dismissDetailAfterFrame();
  }

  void _applyLocation() {
    _supplier = widget.location.queryParameters['supplier'];
    final field = RevenueField.values
        .asNameMap()[widget.location.queryParameters['field']];
    _field = field == RevenueField.staffing ? null : field;
    _dispatchOnly = field == RevenueField.staffing;
    _name.clear();
    _mine = false;
  }

  void _load() {
    _reviews = widget.store?.list(mine: _mine) ?? Future.value([]);
    _catalog = null;
  }

  Future<List<ReviewSupplier>> _loadCatalog() => _catalog ??= _requestCatalog();

  Future<List<ReviewSupplier>> _requestCatalog() async {
    try {
      return await widget.store?.catalog() ?? [];
    } catch (_) {
      _catalog = null;
      rethrow;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _dismissDetailAfterFrame();
    super.dispose();
  }

  void _reset() {
    setState(() {
      _name.clear();
      _supplier = null;
      _field = null;
      _dispatchOnly = false;
    });
    if (widget.location.hasQuery) context.replace(widget.location.path);
  }

  bool _matches(ContractReview row) {
    return (_supplier == null || row.supplierId == _supplier) &&
        _foldCompanyName(row.supplierName)
            .contains(_foldCompanyName(_name.text)) &&
        (_field == null || row.field == _field) &&
        (!_dispatchOnly || row.dispatch);
  }

  Future<void> _edit([ContractReview? existing]) async {
    final store = widget.store;
    if (store == null) return;
    final saved = await _reviewDialog<String>(
      context,
      _ReviewWizard(
        store: store,
        catalog: _loadCatalog,
        existing: existing,
        initialSupplier: _supplier,
        initialField: _field,
        initialDispatch: _dispatchOnly,
        buyerName: widget.buyerName,
        industry: widget.industry,
        sample: widget.sample,
      ),
      label: '계약후기 작성',
    );
    if (!mounted || saved == null) return;
    setState(() {
      _mine = true;
      _reviews = store.list(mine: true);
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(saved)));
  }

  Future<void> _withdraw(ContractReview row) async {
    final store = widget.store;
    if (store == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('계약후기를 비공개로 전환할까요?'),
        content: const Text('후기 내용은 내 작성 후기에서 다시 볼 수 있습니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('비공개 전환'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await store.save(row, 'withdraw');
      if (mounted) setState(() => _reviews = store.list(mine: _mine));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_failure(error, '후기를 비공개로 전환하지 못했습니다.'))),
        );
      }
    }
  }

  void _details(ContractReview row) {
    context.go(
      widget.location
          .replace(
            queryParameters: {
              ...widget.location.queryParameters,
              'review': row.id,
            },
          )
          .toString(),
    );
  }

  void _dismissDetailAfterFrame() {
    final route = _detailRoute;
    _detailRoute = null;
    _visibleDetail = null;
    if (route != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (route.isActive) route.navigator?.removeRoute(route);
      });
    }
  }

  void _showLinkedDetail(ContractReview row) {
    if (_visibleDetail == row.id) return;
    _visibleDetail = row.id;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted ||
          widget.location.queryParameters['review'] != row.id ||
          _detailRoute != null) {
        return;
      }
      final navigator = Navigator.of(context, rootNavigator: true);
      final route = DialogRoute<void>(
        context: context,
        barrierLabel: '계약후기 상세',
        useSafeArea: false,
        builder: (context) => _reviewPanel(
          context,
          _ReviewSheet(
            title: '계약후기 상세',
            body: _ReviewContent(row: row, mine: _mine, sample: widget.sample),
          ),
        ),
      );
      _detailRoute = route;
      await navigator.push(route);
      if (!mounted || !identical(_detailRoute, route)) return;
      final listLocation = widget.location
          .replace(
            queryParameters: {...widget.location.queryParameters}
              ..remove('review'),
          )
          .toString();
      if (!backInBrowser(expectedLocation: listLocation)) {
        Router.neglect(context, () => context.go(listLocation));
      }
    });
  }

  @override
  Widget build(BuildContext context) => PageSurface(
    scrollId: 'buyer-contract-reviews',
    children: [
      SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 8,
          children: [
            const _ReviewTitle(BuyerContractReviewsView.title),
            FilledButton.icon(
              onPressed: widget.store == null ? null : _edit,
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('후기 작성'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 4),
      const Text(
        '실제 맡긴 업무와 운영 경험을 확인하세요',
        style: TextStyle(color: _reviewMuted, fontSize: 14, height: 1.5),
      ),
      const SizedBox(height: 20),
      if (widget.store == null)
        const Text('이 작업공간에서는 계약후기를 이용할 수 없습니다.')
      else ...[
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            for (final (mine, title) in [(false, '공개 후기'), (true, '내 작성 후기')])
              ChoiceChip(
                label: Text(title),
                selected: _mine == mine,
                selectedColor: const Color(0xFFEEE8F6),
                onSelected: (_) {
                  if (_mine == mine) return;
                  setState(() {
                    _mine = mine;
                    _reviews = widget.store!.list(mine: mine);
                  });
                },
              ),
          ],
        ),
        const SizedBox(height: 14),
        FutureBuilder<List<ContractReview>>(
          future: _reviews,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator(
                semanticsLabel: '계약후기 불러오는 중',
              );
            }
            if (snapshot.hasError) {
              return Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_failure(snapshot.error, '계약후기를 불러오지 못했습니다.')),
                    TextButton(
                      onPressed: () => setState(_load),
                      child: const Text('다시 불러오기'),
                    ),
                  ],
                ),
              );
            }
            final allReviews = snapshot.data ?? [];
            final rows = allReviews
                .where((row) => _mine || _matches(row))
                .toList();
            if (widget.location.queryParameters['review']
                case final reviewId?) {
              final detail = rows
                  .where((row) => row.id == reviewId)
                  .firstOrNull;
              if (detail != null) _showLinkedDetail(detail);
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!_mine && allReviews.isNotEmpty) ...[
                  _filters(),
                  const SizedBox(height: 14),
                ],
                if (rows.isEmpty)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xFFFCFAFD),
                      border: Border.all(color: _reviewLine),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 26,
                      ),
                      child: Column(
                        children: [
                          Text(
                            _mine
                                ? '작성한 계약후기가 없어요'
                                : allReviews.isEmpty
                                ? '아직 등록된 계약후기가 없습니다'
                                : '이 조건에 등록된 계약후기가 없어요',
                            textAlign: TextAlign.center,
                          ),
                          if (!_mine && allReviews.isNotEmpty)
                            TextButton(
                              onPressed: _reset,
                              child: const Text('필터 초기화'),
                            ),
                        ],
                      ),
                    ),
                  )
                else ...[
                  Text(
                    '${rows.length}건 · 최신순',
                    style: const TextStyle(color: _reviewMuted, fontSize: 13),
                  ),
                  const SizedBox(height: 10),
                  BuyerFocusSurface(
                    padding: EdgeInsets.zero,
                    borderColor: _reviewLine,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (index, row) in rows.indexed) ...[
                          if (index > 0)
                            const Divider(height: 1, color: _reviewLine),
                          _ReviewCard(
                            row: row,
                            mine: _mine,
                            sample: widget.sample,
                            details: () => _details(row),
                            edit: () => _edit(row),
                            withdraw: () => _withdraw(row),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ],
    ],
  );

  Widget _filters() => Panel(
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_supplier != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: FutureBuilder(
              future: _loadCatalog(),
              builder: (context, snapshot) {
                final name = snapshot.data
                    ?.where((row) => row.id == _supplier)
                    .firstOrNull
                    ?.name;
                final linkedName =
                    widget.location.queryParameters['supplierName'];
                return InputChip(
                  label: Text(
                    name ?? linkedName ?? '선택한 공급기업',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onDeleted: () => setState(() => _supplier = null),
                  deleteButtonTooltipMessage: '공급기업 필터 해제',
                );
              },
            ),
          ),
        LayoutBuilder(
          builder: (context, size) {
            final controls = <Widget>[
              TextField(
                controller: _name,
                decoration: const InputDecoration(
                  labelText: '공급기업명 검색',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (_) => setState(() => _supplier = null),
              ),
              DropdownButtonFormField<RevenueField>(
                key: ValueKey(_field),
                initialValue: _field,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '업무 분야'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('전체 분야')),
                  for (final field in reviewFields)
                    DropdownMenuItem(value: field, child: Text(field.label)),
                ],
                onChanged: (value) => setState(() => _field = value),
              ),
            ];
            return size.maxWidth >= 650
                ? Row(
                    children: [
                      for (var i = 0; i < controls.length; i++) ...[
                        if (i > 0) const SizedBox(width: 14),
                        Expanded(child: controls[i]),
                      ],
                    ],
                  )
                : Column(
                    children: [
                      for (final control in controls)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: control,
                        ),
                    ],
                  );
          },
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilterChip(
              label: const Text('계약 유형 · 근로자파견'),
              selected: _dispatchOnly,
              onSelected: (value) => setState(() => _dispatchOnly = value),
            ),
            TextButton(onPressed: _reset, child: const Text('필터 초기화')),
          ],
        ),
      ],
    ),
  );
}

Future<T?> _reviewDialog<T>(
  BuildContext context,
  Widget content, {
  required String label,
}) => showDialog<T>(
  context: context,
  barrierLabel: label,
  useSafeArea: false,
  builder: (context) => _reviewPanel(context, content),
);

Widget _reviewPanel(BuildContext context, Widget content) {
  final mobile = MediaQuery.sizeOf(context).width < 760;
  return Dialog(
    alignment: Alignment.centerRight,
    insetPadding: EdgeInsets.zero,
    backgroundColor: Colors.white,
    constraints: BoxConstraints(
      maxWidth: mobile ? double.infinity : 552,
      minWidth: mobile ? MediaQuery.sizeOf(context).width : 0,
    ),
    shape: const RoundedRectangleBorder(),
    child: SafeArea(
      child: SizedBox.expand(
        key: const ValueKey('contract-review-panel'),
        child: content,
      ),
    ),
  );
}

class _ReviewTitle extends StatelessWidget {
  const _ReviewTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      title,
      style: const TextStyle(
        color: buyerSidebarColor,
        fontSize: 28,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _ReviewSheet extends StatelessWidget {
  const _ReviewSheet({
    required this.title,
    required this.body,
    this.footer,
    this.busy = false,
    this.scrollKey,
  });
  final String title;
  final Widget body;
  final Widget? footer;
  final bool busy;
  final Key? scrollKey;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 16, 12, 10),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ),
              IconButton(
                tooltip: '닫기',
                onPressed: busy ? null : () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: _rule),
        Expanded(
          child: SingleChildScrollView(
            key: scrollKey,
            primary: false,
            padding: const EdgeInsets.all(22),
            child: body,
          ),
        ),
        if (footer case final item?) ...[
          const Divider(height: 1, color: _rule),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: item,
          ),
        ],
      ],
    ),
  );
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({
    required this.row,
    required this.mine,
    required this.sample,
    this.details,
    this.edit,
    this.withdraw,
  });

  final ContractReview row;
  final bool mine, sample;
  final VoidCallback? details, edit, withdraw;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, size) {
      final stacked = size.maxWidth < 520;
      final inset = stacked ? 16.0 : 20.0;
      final strengths = _ReviewCardField(
        label: '장점',
        value: row.strengths,
        point: const Color(0xFF398364),
      );
      final cautions = _ReviewCardField(
        label: '단점',
        value: row.cautions,
        point: const Color(0xFFC46E64),
      );
      return DefaultTextStyle.merge(
        style: const TextStyle(
          color: buyerSidebarColor,
          fontSize: 14,
          height: 1.55,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(
              color: const Color(0xFFF7F4FA),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: inset, vertical: 14),
                child: _header(stacked),
              ),
            ),
            const Divider(height: 1, color: _reviewLine),
            Padding(
              padding: EdgeInsets.fromLTRB(inset, 14, inset, 9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (stacked)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        strengths,
                        const Divider(height: 23, color: _reviewLine),
                        cautions,
                      ],
                    )
                  else
                    Table(
                      border: const TableBorder(
                        verticalInside: BorderSide(color: _reviewLine),
                      ),
                      children: [
                        TableRow(
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(right: 18),
                              child: strengths,
                            ),
                            Padding(
                              padding: const EdgeInsets.only(left: 18),
                              child: cautions,
                            ),
                          ],
                        ),
                      ],
                    ),
                  const Divider(height: 26, color: _reviewLine),
                  _ReviewCardField(
                    label: '기타 의견',
                    value: row.otherOpinion,
                    inline: true,
                  ),
                  const SizedBox(height: 11),
                  DefaultTextStyle.merge(
                    style: const TextStyle(color: _reviewMuted, fontSize: 12),
                    child: _ReviewMetadata(row: row, mine: mine, sample: false),
                  ),
                  if (details != null) ...[
                    const Divider(height: 16, color: _reviewLine),
                    Wrap(
                      spacing: 7,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          row.writtenAt > 0
                              ? _reviewDate(row.writtenAt)
                              : '작성일 · 미기재',
                          style: const TextStyle(
                            color: _reviewMuted,
                            fontSize: 12,
                          ),
                        ),
                        TextButton(
                          onPressed: details,
                          child: const Text('상세 보기'),
                        ),
                        if (mine)
                          TextButton(
                            onPressed: edit,
                            child: const Text('후기 수정'),
                          ),
                        if (mine && row.status != ReviewStatus.private)
                          TextButton(
                            onPressed: withdraw,
                            child: const Text('비공개 전환'),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget _header(bool stacked) {
    final company = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _reviewValue(row.supplierName),
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            height: 1.35,
          ),
        ),
        if (sample)
          const Text('샘플', style: TextStyle(color: _reviewMuted, fontSize: 12)),
        const SizedBox(height: 5),
        _ReviewCardField(label: '맡긴 업무', value: row.work, inline: true),
        if (row.field != null || row.dispatch) ...[
          const SizedBox(height: 3),
          Text(
            [
              if (row.field case final field?) field.label,
              if (row.dispatch) '계약 유형 · 근로자파견',
            ].join(' · '),
            style: const TextStyle(color: _reviewMuted, fontSize: 12),
          ),
        ],
      ],
    );
    final start = row.startMonth.trim().replaceAll('-', '.');
    final end = row.endMonth.trim().replaceAll('-', '.');
    final period = Column(
      crossAxisAlignment: stacked
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        const Text('계약기간', style: TextStyle(color: _reviewMuted, fontSize: 12)),
        Text(
          start.isEmpty && end.isEmpty
              ? '미기재'
              : '${_reviewValue(start)} ~ ${_reviewValue(end)}',
          textAlign: stacked ? TextAlign.start : TextAlign.end,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ],
    );
    return stacked
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [company, const SizedBox(height: 9), period],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: company),
              const SizedBox(width: 20),
              period,
            ],
          );
  }
}

String _reviewValue(String value) => value.trim().isEmpty ? '미기재' : value;

class _ReviewCardField extends StatelessWidget {
  const _ReviewCardField({
    required this.label,
    required this.value,
    this.point,
    this.inline = false,
  });

  final String label, value;
  final Color? point;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final heading = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (point case final color?) ...[
          DecoratedBox(
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: const SizedBox.square(dimension: 7),
          ),
          const SizedBox(width: 7),
        ],
        Text(
          label,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ],
    );
    final body = Text(_reviewValue(value));
    return inline
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading,
              const SizedBox(width: 10),
              Expanded(child: body),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [heading, const SizedBox(height: 4), body],
          );
  }
}

class _ReviewMetadata extends StatelessWidget {
  const _ReviewMetadata({
    required this.row,
    required this.mine,
    required this.sample,
  });

  final ContractReview row;
  final bool mine, sample;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 10,
    runSpacing: 6,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(row.authorLabel),
      if (sample)
        const Text('샘플', style: TextStyle(fontWeight: FontWeight.w700)),
      if (mine)
        Text(
          row.status.label,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
    ],
  );
}

class _ReviewContent extends StatelessWidget {
  const _ReviewContent({
    required this.row,
    this.mine = false,
    required this.sample,
  });

  final ContractReview row;
  final bool mine, sample;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    Widget item(String title, String description) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(description.isEmpty ? '작성 전' : description),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          row.supplierName.isEmpty ? '공급기업 선택 전' : row.supplierName,
          style: theme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        if (row.field != null || row.dispatch)
          Text(
            [
              if (row.field != null) row.field!.label,
              if (row.dispatch) '계약 유형 · 근로자파견',
            ].join(' · '),
          ),
        const SizedBox(height: 8),
        item('맡긴 업무', row.work),
        const SizedBox(height: 3),
        Text(
          '운영 기간  ${row.startMonth.isEmpty || row.endMonth.isEmpty ? '작성 전' : '${row.startMonth} ~ ${row.endMonth}'}',
        ),
        const SizedBox(height: 16),
        item('장점', row.strengths),
        const SizedBox(height: 14),
        item('단점', row.cautions),
        const SizedBox(height: 14),
        item('기타 의견', _reviewValue(row.otherOpinion)),
        const SizedBox(height: 12),
        _ReviewMetadata(row: row, mine: mine, sample: sample),
        if (row.writtenAt > 0) ...[
          const SizedBox(height: 12),
          Text('작성일  ${_reviewDate(row.writtenAt)}'),
        ],
      ],
    );
  }
}

String _reviewDate(int value) => DateTime.fromMillisecondsSinceEpoch(
  value,
  isUtc: true,
).add(const Duration(hours: 9)).toIso8601String().substring(0, 10);

String _failure(Object? error, String fallback) =>
    error is WorkspaceException ? error.message : fallback;

class _ReviewWizard extends StatefulWidget {
  const _ReviewWizard({
    required this.store,
    required this.catalog,
    required this.existing,
    required this.initialSupplier,
    required this.initialField,
    required this.initialDispatch,
    required this.buyerName,
    required this.industry,
    required this.sample,
  });

  final ContractReviewStore store;
  final Future<List<ReviewSupplier>> Function() catalog;
  final ContractReview? existing;
  final String? initialSupplier, industry;
  final RevenueField? initialField;
  final bool initialDispatch, sample;
  final String buyerName;

  @override
  State<_ReviewWizard> createState() => _ReviewWizardState();
}

class _ReviewWizardState extends State<_ReviewWizard> {
  final _form = GlobalKey<FormState>();
  final _search = TextEditingController();
  late final String _id = widget.existing?.id ?? newRfpId();
  late Future<List<ReviewSupplier>> _catalog = widget.catalog();
  late ReviewSupplier? _supplier = switch (widget.existing) {
    final review? when review.supplierName.isNotEmpty => (
      id: review.supplierId,
      name: review.supplierName,
    ),
    _ => null,
  };
  late RevenueField? _field = widget.existing?.field ?? widget.initialField;
  late bool _dispatch = widget.existing?.dispatch ?? widget.initialDispatch;
  late bool _consent = widget.existing?.consent ?? false;
  late final _work = TextEditingController(text: widget.existing?.work);
  late final _start = TextEditingController(text: widget.existing?.startMonth);
  late final _end = TextEditingController(text: widget.existing?.endMonth);
  late final _strengths = TextEditingController(
    text: widget.existing?.strengths,
  );
  late final _cautions = TextEditingController(text: widget.existing?.cautions);
  late final _other = TextEditingController(
    text: widget.existing?.otherOpinion,
  );
  List<ReviewSupplier> _suppliers = const [];
  bool _useInitialSupplier = true;
  int _step = 0;
  bool _confirmed = false;
  bool _saving = false;
  String? _error;

  ReviewSupplier? get _selection =>
      _supplier ??
      (_useInitialSupplier
          ? _suppliers
                .where((row) => row.id == widget.initialSupplier)
                .firstOrNull
          : null);

  @override
  void dispose() {
    for (final controller in [
      _search,
      _work,
      _start,
      _end,
      _strengths,
      _cautions,
      _other,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  String get _previewAuthor {
    if (_consent) return widget.buyerName;
    final industry = widget.industry?.trim() ?? '';
    return industry.isEmpty ? '사용기업' : '$industry 사용기업';
  }

  ContractReview get _record {
    final selected = _selection;
    return ContractReview(
      id: _id,
      supplierId: selected?.id ?? '',
      supplierName: selected?.name ?? '',
      externalSupplier: selected != null && selected.id.isEmpty,
      field: _field,
      dispatch: _dispatch,
      work: _work.text.trim(),
      startMonth: _start.text.trim(),
      endMonth: _end.text.trim(),
      strengths: _strengths.text.trim(),
      cautions: _cautions.text.trim(),
      otherOpinion: _other.text.trim(),
      intent: widget.existing?.intent,
      authorLabel: _previewAuthor,
      consent: _consent,
      directUseConfirmed: _confirmed,
      version: widget.existing?.version ?? 0,
    );
  }

  Future<void> _save(String action) async {
    if (_saving || (action == 'submit' && !_confirmed)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.store.save(_record, action);
      if (!mounted) return;
      Navigator.pop(
        context,
        action == 'draft'
            ? '후기를 임시저장했습니다.'
            : '후기를 등록했습니다. 내 작성 후기에서 검토 상태를 확인할 수 있습니다.',
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = _failure(error, '후기를 저장하지 못했습니다. 다시 시도해 주세요.');
        });
      }
    }
  }

  void _next() {
    if (_form.currentState?.validate() != true) return;
    if (_step == 0 && _selection == null) {
      setState(() => _error = '이용한 공급기업을 선택하거나 직접 입력해 주세요.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _supplier = _selection;
      _error = null;
      _step++;
    });
  }

  @override
  Widget build(BuildContext context) => _ReviewSheet(
    title: widget.existing == null ? '계약후기 작성' : '계약후기 수정',
    busy: _saving,
    scrollKey: ValueKey(_step),
    body: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_step + 1}/3 · ${['업체 선택', '후기 내용', '02 · 비교형 카드 미리보기'][_step]}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          if (widget.sample) const Text('체험용 · 작성한 내용은 이 브라우저에 저장됩니다.'),
          if (_step == 0)
            const Text('리핏 밖에서 이용한 업체도 후기 대상으로 선택할 수 있습니다.')
          else if (_step == 1)
            const Text('개인정보, 계약 단가와 비공개 계약 조건은 입력하지 마세요.'),
          const SizedBox(height: 16),
          if (_step == 0)
            _supplierPicker()
          else if (_step == 1)
            ..._experience()
          else ...[
            BuyerFocusSurface(
              padding: EdgeInsets.zero,
              child: _ReviewCard(
                row: _record,
                mine: false,
                sample: widget.sample,
              ),
            ),
            const SizedBox(height: 12),
            CheckboxListTile(
              title: Text('작성 기업명 공개에 동의합니다 · ${widget.buyerName}'),
              subtitle: const Text('선택 사항입니다. 기본적으로 작성 기업명은 비공개입니다.'),
              value: _consent,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _consent = value == true),
            ),
            CheckboxListTile(
              title: const Text('우리 회사가 직접 이용한 업체에 대한 후기입니다'),
              subtitle: const Text('필수 확인 · 이용 사실은 작성자가 확인합니다.'),
              value: _confirmed,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _confirmed = value == true),
            ),
          ],
          if (_error case final message?) ...[
            const SizedBox(height: 14),
            Semantics(
              liveRegion: true,
              child: Text(
                message,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ],
        ],
      ),
    ),
    footer: Wrap(
      spacing: 8,
      runSpacing: 6,
      alignment: WrapAlignment.end,
      children: [
        if (_step > 0)
          TextButton(
            onPressed: _saving
                ? null
                : () => setState(() {
                    _step--;
                    _confirmed = false;
                    _error = null;
                  }),
            child: const Text('이전'),
          ),
        if (_step < 2)
          FilledButton(
            onPressed: _next,
            child: Text(_step == 0 ? '다음' : '미리보기'),
          )
        else ...[
          OutlinedButton(
            onPressed: _saving ? null : () => _save('draft'),
            child: const Text('임시저장'),
          ),
          FilledButton(
            onPressed: _saving || !_confirmed ? null : () => _save('submit'),
            child: Text(_saving ? '저장 중…' : '등록'),
          ),
        ],
      ],
    ),
  );

  Widget _supplierPicker() => FutureBuilder(
    future: _catalog,
    builder: (context, snapshot) {
      _suppliers = snapshot.data ?? [];
      if (_selection case final selected?) {
        return Panel(
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(selected.name),
            subtitle: Text(selected.id.isEmpty ? '직접 입력한 공급기업' : '선택한 공급기업'),
            trailing: TextButton(
              onPressed: () => setState(() {
                _supplier = null;
                _useInitialSupplier = false;
                _search.clear();
              }),
              child: const Text('변경'),
            ),
          ),
        );
      }
      if (snapshot.connectionState != ConnectionState.done) {
        return const LinearProgressIndicator(semanticsLabel: '공급기업 목록 불러오는 중');
      }
      if (snapshot.hasError) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_failure(snapshot.error, '업체 목록을 불러오지 못했습니다.')),
            TextButton(
              onPressed: () => setState(() => _catalog = widget.catalog()),
              child: const Text('다시 불러오기'),
            ),
          ],
        );
      }

      final query = _search.text.trim();
      final folded = _foldCompanyName(query);
      final matches = folded.isEmpty
          ? const <ReviewSupplier>[]
          : _suppliers
                .where(
                  (supplier) =>
                      _foldCompanyName(supplier.name).contains(folded),
                )
                .take(12)
                .toList();
      final canEnter =
          folded.length >= 2 &&
          !_suppliers.any(
            (supplier) => _foldCompanyName(supplier.name) == folded,
          ) &&
          folded != _foldCompanyName(widget.buyerName);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _search,
            maxLength: 120,
            decoration: const InputDecoration(
              labelText: '이용한 공급기업명 검색',
              prefixIcon: Icon(Icons.search),
              counterText: '',
            ),
            onChanged: (_) => setState(() => _error = null),
          ),
          const SizedBox(height: 8),
          if (folded.isEmpty)
            const Text('공급기업명의 일부를 입력해 검색하세요.')
          else if (matches.isEmpty)
            const Text('검색 결과가 없습니다.'),
          for (final row in matches)
            ListTile(title: Text(row.name), onTap: () => _choose(row)),
          if (canEnter)
            OutlinedButton.icon(
              onPressed: () => _choose((id: '', name: query)),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('검색 목록에 없는 업체 직접 입력'),
            ),
        ],
      );
    },
  );

  void _choose(ReviewSupplier supplier) {
    FocusScope.of(context).unfocus();
    setState(() {
      _supplier = supplier;
      _error = null;
    });
  }

  List<Widget> _experience() => [
    _input(_work, '맡긴 업무', 500),
    const SizedBox(height: 14),
    _input(_strengths, '장점', 1200),
    const SizedBox(height: 14),
    _input(_cautions, '단점', 1200),
    const SizedBox(height: 14),
    _month(_start, '계약 시작월'),
    const SizedBox(height: 14),
    _month(_end, '계약 종료월'),
    const SizedBox(height: 14),
    _input(_other, '기타 의견 (선택)', 1200, isRequired: false),
    const SizedBox(height: 14),
    DropdownButtonFormField<RevenueField>(
      initialValue: _field,
      isExpanded: true,
      decoration: const InputDecoration(labelText: '업무 분야 (선택)'),
      items: [
        const DropdownMenuItem(value: null, child: Text('선택 안 함')),
        for (final row in reviewFields)
          DropdownMenuItem(value: row, child: Text(row.label)),
      ],
      onChanged: (value) => _field = value,
    ),
    CheckboxListTile(
      title: const Text('계약 유형 · 근로자파견'),
      value: _dispatch,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      onChanged: (value) => setState(() => _dispatch = value == true),
    ),
  ];

  Widget _input(
    TextEditingController controller,
    String label,
    int limit, {
    bool isRequired = true,
  }) => TextFormField(
    controller: controller,
    decoration: InputDecoration(labelText: label, alignLabelWithHint: true),
    minLines: 2,
    maxLines: 5,
    maxLength: limit,
    validator: (value) => isRequired && (value == null || value.trim().isEmpty)
        ? '$label 항목을 입력해 주세요.'
        : null,
  );

  Widget _month(TextEditingController controller, String label) =>
      TextFormField(
        controller: controller,
        decoration: InputDecoration(labelText: label, hintText: 'YYYY-MM'),
        validator: (value) {
          final month = value?.trim() ?? '';
          if (!RegExp(r'^[1-9][0-9]{3}-(0[1-9]|1[0-2])$').hasMatch(month)) {
            return '연도와 월을 YYYY-MM 형식으로 입력해 주세요.';
          }
          if (identical(controller, _end) &&
              month.compareTo(_start.text.trim()) < 0) {
            return '종료월은 시작월 이후여야 합니다.';
          }
          return null;
        },
      );
}
