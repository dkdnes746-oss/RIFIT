import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../company_summary/buyer_company_catalog.dart';
import '../company_summary/buyer_comparison.dart';
import '../company_summary/contact_center_opinion.dart';
import '../company_summary/dashboard.dart';
import '../company_summary/data.dart' show summaryWholeNumber;
import '../company_summary/pdf_report.dart';
import '../data/buyer_favorites.dart';
import '../data/dart_company_profile.dart';
import '../data/models.dart' show WorkspaceException;
import '../onboarding/components.dart' show blue, navy;
import 'app.dart' show PageSurface, Panel, StatusLabel;
import 'buyer_workspace_style.dart';
import 'buyer_companies_view.dart'
    show BuyerCompanySearchForm, buyerSearchTheme;
import 'buyer_comparison_table.dart';
import 'buyer_contract_reviews_view.dart';
import 'buyer_favorite_picker.dart';
import 'contact_center_comparison_opinion.dart';

const _controlColor = Color(0xFFEDF3FC);

class _DartComparisonAccess extends StatefulWidget {
  const _DartComparisonAccess({
    required super.key,
    required this.access,
    required this.ids,
    required this.field,
    required this.children,
  });

  final DartCompanyRepository access;
  final List<String> ids;
  final RevenueField field;
  final List<Widget> children;

  @override
  State<_DartComparisonAccess> createState() => _DartComparisonAccessState();
}

class _DartComparisonAccessState extends State<_DartComparisonAccess> {
  Future<int?>? _permission;

  @override
  Widget build(BuildContext context) => FutureBuilder<int?>(
    future: _permission,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const LinearProgressIndicator();
      }
      if (snapshot.connectionState == ConnectionState.done &&
          !snapshot.hasError) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (snapshot.data case final remaining?)
              Text('이번 달 남은 무료 비교 $remaining개 분야'),
            ...widget.children,
          ],
        );
      }
      return Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (snapshot.error case final WorkspaceException error)
              Semantics(liveRegion: true, child: Text(error.message))
            else if (snapshot.hasError)
              const Text('비교 권한을 확인하지 못했습니다.'),
            const Text('공시 비교에는 기존 분야별 무료 비교 기준이 적용됩니다.'),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => setState(() {
                _permission = widget.access.authorizeDartComparison(
                  widget.field.name,
                  widget.ids,
                );
              }),
              child: const Text('공시 비교 보기'),
            ),
          ],
        ),
      );
    },
  );
}

class BuyerCompareView extends StatefulWidget {
  const BuyerCompareView({
    super.key,
    required this.session,
    required this.favorites,
    required this.recommendation,
    this.profiles = const [],
    this.dartError = false,
    this.dartAccess,
    this.publicSourceData = false,
    this.includePreviewSamples = false,
  });

  final BuyerComparisonSession session;
  final BuyerFavorites favorites;
  final bool recommendation;
  final List<DartCompanyProfile> profiles;
  final bool dartError;
  final DartCompanyRepository? dartAccess;
  final bool publicSourceData;
  final bool includePreviewSamples;

  @override
  State<BuyerCompareView> createState() => _BuyerCompareViewState();
}

class _BuyerCompareViewState extends State<BuyerCompareView> {
  BuyerComparisonSession get session => widget.session;
  bool get _officialSelected =>
      session.companies.any((row) => row.dartProfile != null);
  bool get _sampleSelected =>
      session.companies.any((row) => row.dartProfile == null);
  List<ComparisonCompany> get _catalog => [
    if (!_sampleSelected)
      for (final profile in widget.profiles)
        ComparisonCompany.fromDart(profile),
    if (!_officialSelected &&
        (!widget.publicSourceData || widget.includePreviewSamples))
      ...buyerComparisonCatalog,
  ];
  bool _editing = false;
  bool _showFavorites = false;
  late var _field = session.recommendation.field;
  late final _tasks = {...session.recommendation.tasks};

  void _open(ComparisonCompany company) {
    final field = widget.recommendation
        ? session.recommendation.field
        : session.filter.operation ??
              session.filter.field ??
              RevenueField.logistics;
    context.go(
      Uri(
        path: '/work/buyer/companies',
        queryParameters: {
          'company': company.id,
          'fromComparison': widget.recommendation ? 'recommend' : 'direct',
          'reviewField': field.name,
        },
      ).toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = buyerSearchTheme(context);
    return Theme(
      data: theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(outlineVariant: summaryBorder),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: navy,
            foregroundColor: Colors.white,
            minimumSize: const Size(0, 46),
          ),
        ),
      ),
      child: Builder(
        builder: (context) => PageSurface(
          children: [
            if (widget.recommendation)
              ..._recommendation(context)
            else
              ..._direct(context),
          ],
        ),
      ),
    );
  }

  List<Widget> _direct(BuildContext context) {
    final selection = session.companies;
    final search = session.filter;
    final comparisonField =
        search.operation ?? search.field ?? RevenueField.logistics;
    final atLimit = selection.length >= comparisonLimit;
    final dartIds =
        selection
            .where((row) => row.dartProfile != null)
            .map((row) => row.id)
            .toList()
          ..sort();

    return [
      _ComparisonPageHeading(
        title: '업체 비교',
        subtitle: '한눈에 읽는 비교표',
        description: '선택한 업체의 재무 규모와 수행 실적을 같은 기준으로 비교합니다.',
        sourceLabel: widget.publicSourceData && !widget.includePreviewSamples
            ? 'OpenDART 공개 공시'
            : _officialSelected
            ? (selection.any(
                    (company) =>
                        company.dartProfile?.data['qaReviewed'] == true,
                  )
                  ? 'QA · OpenDART 원문 검증'
                  : 'OpenDART 승인 공시')
            : _sampleSelected || widget.profiles.isEmpty
            ? '샘플 · 가상 데이터'
            : '승인 공시 및 샘플',
      ),
      const SizedBox(height: 12),
      _selectionPanel(context, selection),
      if (widget.dartError) const Text('DART 비교 자료를 불러오지 못했습니다.'),
      if (_showFavorites && !_officialSelected) ...[
        const SizedBox(height: 12),
        BuyerFavoritePicker(
          favorites: widget.favorites,
          session: session,
          onClose: () => setState(() => _showFavorites = false),
          onOpenCompany: _open,
          profiles: widget.includePreviewSamples ? widget.profiles : const [],
        ),
      ],
      if (_editing) ...[
        const SizedBox(height: 12),
        ..._picker(context, search, atLimit: atLimit),
      ],
      if (_officialSelected && _sampleSelected)
        const Text('승인 공시를 비교하려면 샘플 업체를 선택에서 빼세요.')
      else if (selection.length >= 2) ...[
        const SizedBox(height: 14),
        if (dartIds.isEmpty || widget.publicSourceData)
          ..._comparisonContent(selection, comparisonField)
        else if (widget.dartAccess case final access?)
          _DartComparisonAccess(
            key: ValueKey((comparisonField, dartIds.join(','))),
            access: access,
            ids: dartIds,
            field: comparisonField,
            children: _comparisonContent(selection, comparisonField),
          ),
      ],
    ];
  }

  List<Widget> _comparisonContent(
    List<ComparisonCompany> selection,
    RevenueField field,
  ) {
    final opinion = _ComparisonOpinion(companies: selection, field: field);
    return [
      BuyerComparisonTable(
        companies: selection,
        field: field,
        onOpen: _open,
        reportSections: opinion.reportSections,
      ),
      _reviewLinks(selection, field),
      const SizedBox(height: 12),
      opinion,
    ];
  }

  Widget _reviewLinks(List<ComparisonCompany> companies, RevenueField field) =>
      Wrap(
        spacing: 12,
        children: [
          for (final company in companies)
            BuyerContractReviewLink(
              supplierId: company.id,
              supplierName: company.name,
              showSupplierName: true,
              field: field,
            ),
        ],
      );

  Widget _selectionPanel(
    BuildContext context,
    List<ComparisonCompany> selection,
  ) {
    final pills = [
      for (final company in selection)
        DecoratedBox(
          decoration: BoxDecoration(
            color: _controlColor,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    company.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      color: navy,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '${company.name} 제거',
                  onPressed: () => setState(() => session.remove(company)),
                  icon: const Icon(
                    Icons.close,
                    size: 16,
                    color: summarySecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
    ];
    return _controls(
      context,
      title: comparisonDirectLabel,
      status: '${selection.length}/$comparisonLimit곳 선택',
      items: pills,
      note: selection.length < 2 ? '업체를 2곳 이상 선택하면 비교표가 표시됩니다.' : null,
      secondaryAction: !widget.favorites.available || _officialSelected
          ? null
          : OutlinedButton.icon(
              key: const ValueKey('comparison-open-favorites'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => setState(() {
                _showFavorites = !_showFavorites;
                _editing = false;
              }),
              icon: const Icon(Icons.favorite_border, size: 18),
              label: Text(_showFavorites ? '찜한 기업 닫기' : '찜한 기업 불러오기'),
            ),
      action: _controlButton(
        _editing
            ? '선택 완료'
            : selection.isEmpty
            ? '업체 선택'
            : '선택 변경',
        () => setState(() {
          _editing = !_editing;
          _showFavorites = false;
        }),
      ),
    );
  }

  FilledButton _controlButton(String label, VoidCallback onPressed) =>
      FilledButton(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        onPressed: onPressed,
        child: Text(label),
      );

  Widget _controls(
    BuildContext context, {
    required String title,
    required String status,
    required List<Widget> items,
    required Widget action,
    Widget? secondaryAction,
    String? note,
  }) {
    final hint = note == null
        ? null
        : Text(note, style: const TextStyle(color: summarySecondary));
    return Panel(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: comparisonHeading(context, title)),
              const SizedBox(width: 8),
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  status,
                  style: const TextStyle(
                    color: blue,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, size) {
              final actions = secondaryAction == null
                  ? action
                  : Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 6,
                      children: [secondaryAction, action],
                    );
              if (size.maxWidth >= 565) {
                return Row(
                  children: [
                    if (items.isEmpty && hint != null) ...[
                      Expanded(child: hint),
                      const SizedBox(width: 8),
                    ] else
                      for (final item in items) ...[
                        Expanded(child: item),
                        const SizedBox(width: 8),
                      ],
                    SizedBox(
                      width: secondaryAction == null
                          ? 144
                          : (size.maxWidth >= 670 ? 300 : 178),
                      child: actions,
                    ),
                  ],
                );
              }
              final pillWidth = size.maxWidth >= 404
                  ? (size.maxWidth - 8) / 2
                  : size.maxWidth;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (items.isEmpty && hint != null)
                    hint
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final item in items)
                          SizedBox(width: pillWidth, child: item),
                      ],
                    ),
                  const SizedBox(height: 8),
                  actions,
                ],
              );
            },
          ),
          if (items.isNotEmpty && hint != null) ...[
            const SizedBox(height: 6),
            hint,
          ],
        ],
      ),
    );
  }

  List<Widget> _picker(
    BuildContext context,
    BuyerCompanyFilter search, {
    required bool atLimit,
  }) {
    final results = search
        .applyTo(_catalog.map((row) => row.company))
        .map((company) => company.id)
        .toSet();
    return [
      BuyerCompanySearchForm(
        appliedLocation: Uri(
          path: comparisonDirectPath,
          queryParameters: search.query,
        ),
        appliedFilter: search,
        hasSearch: true,
        showOperationFilter: true,
        onSubmit: (filter) => setState(() => session.filter = filter),
      ),
      const SizedBox(height: 14),
      Panel(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            comparisonHeading(context, '검색 결과 ${results.length}곳'),
            const SizedBox(height: 6),
            if (atLimit) ...[
              const Text(
                '최대 3곳을 선택했습니다. 교체하려면 기존 업체를 먼저 제거하세요.',
                style: TextStyle(color: summarySecondary),
              ),
              const SizedBox(height: 6),
            ],
            if (results.isEmpty)
              const Text('조건에 맞는 기업이 없습니다.')
            else
              for (final company in _catalog.where(
                (row) => results.contains(row.id),
              )) ...[
                const Divider(height: 1, color: summaryBorder),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    company.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${company.company.referenceSalesLabel}${widget.profiles.isEmpty ? '' : ' · ${company.dartProfile == null
                              ? '샘플 · 가상 데이터'
                              : company.dartProfile?.isPublicSource == true
                              ? 'OpenDART 공개 공시'
                              : company.dartProfile?.data['qaReviewed'] == true
                              ? 'QA · OpenDART 원문 검증'
                              : 'OpenDART 승인 공시'}'}',
                  ),
                  trailing: OutlinedButton(
                    key: ValueKey('comparison-add-${company.id}'),
                    onPressed: atLimit || session.contains(company)
                        ? null
                        : () => setState(() => session.add(company)),
                    child: Semantics(
                      label: session.contains(company)
                          ? '${company.name} 선택됨'
                          : '${company.name} 추가',
                      excludeSemantics: true,
                      child: Text(session.contains(company) ? '선택됨' : '추가'),
                    ),
                  ),
                ),
              ],
          ],
        ),
      ),
    ];
  }

  List<Widget> _recommendation(BuildContext context) {
    final request = session.recommendation;
    final candidates = request.candidates;
    final companies = candidates.map((match) => match.company).toList();
    final opinion = _ComparisonOpinion(
      companies: companies,
      field: request.field,
      recommendations: candidates,
    );
    final note = switch (candidates.length) {
      2 => null,
      1 => '선택한 업무와 겹치는 수행 이력이 확인된 업체가 1곳입니다.',
      _ when availableRecommendationTasks(request.field).isEmpty =>
        '이 분야에는 확인된 샘플 수행 사례가 없습니다.',
      _ when request.tasks.isEmpty => '추천을 받으려면 필요한 업무를 1개 이상 선택하세요.',
      _ => '선택한 업무와 겹치는 수행 이력이 없습니다.',
    };
    return [
      const _ComparisonPageHeading(
        title: comparisonRecommendationLabel,
        subtitle: '유사 업무와 실적 비교',
        description: '필요한 분야와 업무를 기준으로 수행 이력이 확인된 업체를 최대 2곳 비교합니다.',
      ),
      const SizedBox(height: 12),
      _controls(
        context,
        title: '추천 조건',
        status: '추천 업체 ${candidates.length}곳',
        items: [
          _criterion('분야', request.field.label),
          _criterion(
            '업무',
            request.tasks.isEmpty ? '미선택' : request.tasks.join(' · '),
          ),
        ],
        note: note,
        action: _controlButton(
          _editing ? '조건 닫기' : '조건 변경',
          () => setState(() {
            _editing = !_editing;
            if (_editing) {
              _field = request.field;
              _tasks
                ..clear()
                ..addAll(request.tasks);
            }
          }),
        ),
      ),
      if (_editing) ...[
        const SizedBox(height: 12),
        _recommendationEditor(context),
      ],
      if (candidates.isNotEmpty) ...[
        const SizedBox(height: 14),
        BuyerComparisonTable(
          companies: companies,
          field: request.field,
          onOpen: _open,
          reportTitle: comparisonRecommendationLabel,
          reportSections: () => [
            PdfReportSection(
              '추천 조건',
              paragraphs: [
                '업무 · ${request.tasks.isEmpty ? '미선택' : request.tasks.join(' · ')}',
                ?note,
              ],
            ),
            ...opinion.reportSections(),
          ],
        ),
        _reviewLinks(companies, request.field),
        const SizedBox(height: 12),
        opinion,
      ],
    ];
  }

  Widget _criterion(String label, String value) => DecoratedBox(
    decoration: BoxDecoration(
      color: _controlColor,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Container(
      constraints: const BoxConstraints(minHeight: 40),
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Text.rich(
        TextSpan(
          style: const TextStyle(color: navy, fontWeight: FontWeight.w700),
          children: [
            TextSpan(
              text: '$label  ',
              style: const TextStyle(
                color: summarySecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
            TextSpan(text: value),
          ],
        ),
      ),
    ),
  );

  Widget _recommendationEditor(BuildContext context) {
    final tasks = availableRecommendationTasks(_field);
    final fieldControl = DropdownButtonFormField<RevenueField>(
      key: const ValueKey('recommendation-field'),
      initialValue: _field,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: '필요 분야',
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(9)),
      ),
      items: [
        for (final field in RevenueField.values)
          DropdownMenuItem(value: field, child: Text(field.label)),
      ],
      onChanged: (field) {
        if (field == null || field == _field) return;
        setState(() {
          _field = field;
          _tasks.clear();
        });
      },
    );
    final taskControl = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('필요 업무', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 5),
        if (tasks.isEmpty)
          const Text('이 분야에는 확인된 샘플 업무가 없습니다.')
        else
          Wrap(
            spacing: 7,
            runSpacing: 6,
            children: [
              for (final task in tasks)
                FilterChip(
                  key: ValueKey('recommendation-task-$task'),
                  label: Text(task),
                  selectedColor: _controlColor,
                  checkmarkColor: blue,
                  selected: _tasks.contains(task),
                  onSelected: (selected) => setState(() {
                    if (selected) {
                      _tasks.add(task);
                    } else {
                      _tasks.remove(task);
                    }
                  }),
                ),
            ],
          ),
      ],
    );
    final apply = _controlButton(
      '업체 추천 보기',
      () => setState(() {
        session.recommendation = RecommendationRequest(
          _field,
          Set.unmodifiable(_tasks),
        );
        _editing = false;
      }),
    );
    return Panel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          comparisonHeading(context, '필요한 분야와 업무'),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, size) => size.maxWidth >= 615
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: 180, child: fieldControl),
                      const SizedBox(width: 14),
                      Expanded(child: taskControl),
                      const SizedBox(width: 14),
                      apply,
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      fieldControl,
                      const SizedBox(height: 12),
                      taskControl,
                      const SizedBox(height: 12),
                      apply,
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _ComparisonPageHeading extends StatelessWidget {
  const _ComparisonPageHeading({
    required this.title,
    required this.subtitle,
    required this.description,
    this.sourceLabel = '샘플 · 가상 데이터',
  });
  final String title;
  final String subtitle;
  final String description;
  final String sourceLabel;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        runSpacing: 6,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 14,
            runSpacing: 0,
            children: [
              Semantics(
                header: true,
                container: true,
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: navy,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.6,
                  ),
                ),
              ),
              Text(
                subtitle,
                style: const TextStyle(
                  color: summarySecondary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          StatusLabel(sourceLabel, accent: true),
        ],
      ),
      const SizedBox(height: 4),
      Text(description, style: const TextStyle(color: summarySecondary)),
    ],
  );
}

typedef _OpinionValue = ({String company, double value});

class _ComparisonOpinion extends StatelessWidget {
  const _ComparisonOpinion({
    required this.companies,
    required this.field,
    this.recommendations = const [],
  });
  final List<ComparisonCompany> companies;
  final RevenueField field;
  final List<RecommendedCompany> recommendations;

  List<_OpinionValue> _values(double? Function(ComparisonCompany) select) => [
    for (final company in companies)
      if (select(company) case final value? when value.isFinite)
        (company: company.name, value: value),
  ]..sort((first, next) => next.value.compareTo(first.value));

  List<TextSpan> _leader(
    String label,
    List<_OpinionValue> values,
    String unit,
  ) {
    if (values.isEmpty) {
      return [TextSpan(text: '$label 비교에 필요한 동일 기준 자료가 미확인입니다. ')];
    }
    final maximum = values.first.value;
    final leading = values.takeWhile((row) => row.value == maximum).toList();
    final number = summaryWholeNumber(maximum);
    return [
      TextSpan(
        text: values.length == 1
            ? '동일 기준으로 $label이 확인된 곳은 '
            : '$label이 가장 높은 곳은 ',
      ),
      TextSpan(
        text: '${leading.map((row) => row.company).join(', ')} ($number$unit)',
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      TextSpan(
        text: values.length == 1
            ? ' 한 곳입니다. '
            : leading.length > 1
            ? '이며, ${leading.length}곳이 같은 최고치를 기록했습니다. '
            : '입니다. ',
      ),
    ];
  }

  double _spread(List<_OpinionValue> values) =>
      values.first.value - values.last.value;

  Widget _paragraph(List<TextSpan> spans) => Text.rich(
    TextSpan(children: spans),
    style: const TextStyle(color: summaryText, fontSize: 15, height: 1.6),
  );

  String _operatingStatus(ComparisonCompany company) {
    final project = company.project;
    final work = company.work[field];
    if (project == null || work == null || work.isEmpty) {
      return '${field.label} 수행 사례 미확인';
    }
    return '$project · ${work.join('·')}';
  }

  List<PdfReportSection> reportSections() {
    if (hasContactCenterOpinion(companies, field)) {
      return ContactCenterComparisonOpinion.reportSections;
    }
    if (companies.any((company) => company.dartProfile != null)) {
      return [
        PdfReportSection(
          '종합 의견',
          paragraphs: [
            for (final company in companies)
              if (company.dartProfile case final profile?)
                '${company.name} · ${field.label} · ${profile.operationEvidence(field.name) ?? '운영 근거 미확인'}',
            '발주 전 실제 수행 업무·운영 기간과 함께 재무의 결산기간·연결 범위·통화를 확인하세요.',
          ],
        ),
      ];
    }
    final indicators = <TextSpan>[
      ..._leader('전사 매출', _values((company) => company.sales), '억 원'),
      ..._leader(
        '${field.label} 매출액',
        _values((company) => company.fieldSales(field)),
        '억 원',
      ),
      ..._leader(
        '전사 매출 중 ${field.label} 비중',
        _values((company) => company.fieldShare(field)),
        '%',
      ),
      ..._leader('전사 영업이익률', _values((company) => company.margin), '%'),
    ];
    return [
      PdfReportSection(
        '종합 의견',
        paragraphs: [
          TextSpan(children: indicators).toPlainText(),
          for (final company in companies)
            '${company.name} · ${_operatingStatus(company)}',
        ],
      ),
      PdfReportSection(
        recommendations.isEmpty ? '발주 전 확인' : '추천 근거와 추가 확인',
        paragraphs: [
          if (recommendations.isEmpty)
            for (final company in companies)
              '${company.name} · ${company.followUp}'
          else
            for (final match in recommendations)
              '${match.company.name} · ${match.matching.join('·')} 수행 이력 · '
                  '${match.missing.isEmpty ? match.company.followUp : '${match.missing.join('·')} 실적을 확인하세요.'}',
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (hasContactCenterOpinion(companies, field)) {
      return const ContactCenterComparisonOpinion();
    }
    if (companies.any((company) => company.dartProfile != null)) {
      return BuyerFocusSurface(
        color: buyerNeutral,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            comparisonHeading(context, '종합 의견'),
            const SizedBox(height: 8),
            for (final company in companies)
              if (company.dartProfile case final profile?)
                Text(
                  '${company.name} · ${field.label} · ${profile.operationEvidence(field.name) ?? '운영 근거 미확인'}',
                ),
            const SizedBox(height: 6),
            if (field == RevenueField.contactCenter) ...[
              const Text(
                '회사별 공시 매출에 포함된 서비스 범위가 달라 부문 매출액과 비중으로 순위를 매길 수 없습니다.',
              ),
              const SizedBox(height: 8),
              const Text(
                '상담센터 운영만 위탁할 때',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const Text(
                '유사 상담 채널의 처리량, 상담 인력 배치, 교육·품질관리와 응대 수준을 확인하세요. 운영 인건비와 관리비를 구분한 견적을 요청하세요.',
              ),
              const SizedBox(height: 8),
              const Text(
                '시스템 구축까지 맡길 때',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const Text(
                '기존 상담 시스템과의 연동, AICC·클라우드의 구축 및 유지보수 범위, 데이터 반출과 전환 비용을 확인하세요. 구축비와 운영비를 나눠 검토하세요.',
              ),
            ] else
              const Text('발주 전 실제 수행 업무·운영 기간과 함께 재무의 결산기간·연결 범위·통화를 확인하세요.'),
          ],
        ),
      );
    }
    final sales = _values((company) => company.sales);
    final fieldSales = _values((company) => company.fieldSales(field));
    final shares = _values((company) => company.fieldShare(field));
    final margins = _values((company) => company.margin);
    final missing = companies.length - sales.length;
    final area = field.label;
    return BuyerFocusSurface(
      color: buyerNeutral,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          comparisonHeading(context, '종합 의견'),
          const SizedBox(height: 8),
          _paragraph([
            const TextSpan(
              text: '$comparisonYear년 별도 재무 기준으로 업체별 규모를 비교했습니다. ',
            ),
            ..._leader('전사 매출', sales, '억 원'),
            if (sales.length > 1)
              TextSpan(
                text:
                    '자료가 확인된 ${sales.length}곳의 매출은 '
                    '${summaryWholeNumber(sales.last.value)}억 원에서 ${summaryWholeNumber(sales.first.value)}억 원까지로, '
                    '최고·최저 간 차이는 ${summaryWholeNumber(_spread(sales))}억 원입니다. ',
              ),
            if (missing > 0)
              TextSpan(text: '선택한 업체 중 $missing곳은 동일 기준의 전사 매출이 미확인입니다.'),
          ]),
          const SizedBox(height: 8),
          _paragraph([
            if (fieldSales.isEmpty)
              TextSpan(text: '$area 분야는 동일 기준의 매출액과 전사 매출에서 차지하는 비중이 미확인입니다.')
            else ...[
              ..._leader('$area 매출액', fieldSales, '억 원'),
              ..._leader('전사 매출 중 $area 비중', shares, '%'),
              if (fieldSales.length > 1)
                TextSpan(
                  text:
                      '확인된 업체 간 해당 분야 매출액의 최고·최저 차이는 '
                      '${summaryWholeNumber(_spread(fieldSales))}억 원이고, 비중의 차이는 '
                      '${summaryWholeNumber(_spread(shares))}%입니다.',
                ),
            ],
          ]),
          const SizedBox(height: 8),
          _paragraph([
            ..._leader('전사 영업이익률', margins, '%'),
            if (margins.length > 1)
              TextSpan(
                text:
                    '확인된 업체 간 영업이익률의 최고·최저 차이는 ${summaryWholeNumber(_spread(margins))}%입니다. ',
              ),
            const TextSpan(
              text:
                  '영업이익률은 전사 매출과 전사 영업이익으로 계산했습니다. '
                  '운영 역량은 수행 실적을, 입찰 적격 여부는 공고 요건을, 해당 분야의 수익성은 분야별 손익자료를 확인해 판단할 수 있습니다.',
            ),
          ]),
          const Divider(height: 22, color: summaryBorder),
          comparisonHeading(context, '유사 운영 업체 현황'),
          const SizedBox(height: 4),
          for (final company in companies)
            Text('${company.name} · ${_operatingStatus(company)}'),
          if (recommendations.isEmpty) ...[
            const Divider(height: 22, color: summaryBorder),
            comparisonHeading(context, '발주 전 확인'),
            const SizedBox(height: 5),
            for (final company in companies)
              Text('${company.name} · ${company.followUp}'),
          ],
          if (recommendations.isNotEmpty) ...[
            const Divider(height: 22, color: summaryBorder),
            comparisonHeading(context, '추천 근거와 추가 확인'),
            for (final match in recommendations) ...[
              const SizedBox(height: 8),
              Text(
                match.company.name,
                style: const TextStyle(
                  color: navy,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text('추천 이유 · ${match.matching.join('·')} 수행 이력'),
              Text(
                '추가 확인 · ${match.missing.isEmpty ? match.company.followUp : '${match.missing.join('·')} 실적을 확인하세요.'}',
              ),
            ],
          ],
        ],
      ),
    );
  }
}
