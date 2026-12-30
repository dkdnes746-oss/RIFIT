import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../company_summary/buyer_company_catalog.dart';
import '../company_summary/buyer_comparison.dart';
import '../company_summary/dashboard.dart';
import '../company_summary/data.dart'
    show companySummarySample, summaryWholeNumber;
import '../company_summary/pdf_report.dart';
import '../data/dart_company_profile.dart';
import '../data/trade_relations.dart';
import 'app.dart' show PageSurface, Panel, StatusLabel;
import 'buyer_contract_reviews_view.dart';
import 'dart_company_summary.dart';
import 'pdf_download_button.dart';
import 'browser_back_stub.dart'
    if (dart.library.js_interop) 'browser_back_web.dart';

extension BuyerCompanyLocation on Uri {
  Uri get removeCompanySelection => replace(
    queryParameters: {...queryParameters, 'search': '1'}
      ..remove('company')
      ..remove('field')
      ..remove('operation')
      ..remove('scale'),
  );
}

ThemeData buyerSearchTheme(BuildContext context) {
  final theme = Theme.of(context);
  return theme.copyWith(
    textTheme: theme.textTheme.apply(
      fontFamily: 'Pretendard',
      fontFamilyFallback: const ['NotoSansKR'],
    ),
  );
}

class RoleCompanyDashboard extends StatelessWidget {
  const RoleCompanyDashboard({
    super.key,
    required this.comparePath,
    required this.location,
    this.profiles = const [],
    this.loadTradeRelations,
    this.dartLoading = false,
    this.dartError = false,
    this.publicSourceData = false,
    this.includePreviewSamples = false,
  });

  final String comparePath;
  final Uri location;
  final List<DartCompanyProfile> profiles;
  final Future<List<TradeRelation>> Function(String companyId)?
  loadTradeRelations;
  final bool dartLoading;
  final bool dartError;
  final bool publicSourceData;
  final bool includePreviewSamples;

  @override
  Widget build(BuildContext context) {
    final query = location.queryParameters;
    final filter = BuyerCompanyFilter(name: query['name'] ?? '');
    final hasSearch = query['search'] == '1' || query.containsKey('company');
    final comparisonRoute = comparisonReturnPath(location);
    final defaultProfile = hasSearch
        ? null
        : profiles
              .where((profile) => profile.id == hyosungItxProfileId)
              .firstOrNull;
    final comparison =
        (publicSourceData && !includePreviewSamples
                ? const <ComparisonCompany>[]
                : buyerComparisonCatalog)
            .where((company) => company.id == query['company'])
            .firstOrNull;
    final dartProfile = profiles
        .where((item) => item.id == query['company'])
        .firstOrNull;
    final records = {
      if (!publicSourceData || includePreviewSamples)
        for (final entry in buyerCompanyCatalog) entry.id: entry,
      if (includePreviewSamples)
        for (final entry in buyerComparisonCatalog) entry.id: entry.company,
    };
    for (final profile in profiles) {
      records[profile.id] = BuyerCompanyRecord.fromDart(profile);
    }
    final selection = records[query['company']] ?? comparison?.company;
    final searchTheme = buyerSearchTheme(context);
    RevenueField? reviewField(BuyerCompanyRecord company) =>
        RevenueField.values.asNameMap()[query['reviewField']] ??
        (company.operationalFields.length == 1
            ? company.operationalFields.single
            : null) ??
        (company.fieldRevenues.length == 1
            ? company.fieldRevenues.keys.single
            : null);

    void search(BuyerCompanyFilter next) =>
        context.go(location.replace(queryParameters: next.query).toString());

    void select(BuyerCompanyRecord company) => context.go(
      location
          .replace(queryParameters: {...filter.query, 'company': company.id})
          .toString(),
    );

    void returnToResults() {
      final results =
          comparisonRoute ?? location.removeCompanySelection.toString();
      if (!backInBrowser(expectedLocation: results)) {
        Router.neglect(context, () => context.go(results));
      }
    }

    if (dartProfile != null) {
      return PageSurface(
        scrollId: 'dart-company-${dartProfile.id}',
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: returnToResults,
              icon: const BackButtonIcon(),
              label: Text(
                comparisonRoute == null ? '검색 결과로 돌아가기' : '업체 비교로 돌아가기',
              ),
            ),
          ),
          const SizedBox(height: 8),
          DartCompanySummary(
            key: ValueKey(dartProfile.id),
            profile: dartProfile,
            loadTradeRelations: loadTradeRelations,
          ),
          BuyerContractReviewLink(
            supplierId: dartProfile.id,
            supplierName: dartProfile.name,
            field: reviewField(records[dartProfile.id]!),
          ),
          if (comparisonRoute == null) ...[
            const SizedBox(height: 22),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                onPressed: () => context.go(comparePath),
                child: const Text('업체 비교로 이동'),
              ),
            ),
          ],
        ],
      );
    }

    return PageSurface(
      scrollId: selection != null
          ? 'buyer-company-${selection.id}'
          : 'buyer-company-results-${filter.query}',
      children: [
        LayoutBuilder(
          builder: (context, size) {
            final heading = Semantics(
              header: true,
              child: Text(
                '기업정보 대시보드',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            );
            final searchBar = Theme(
              data: searchTheme,
              child: BuyerCompanySearchForm(
                key: const ValueKey('buyer-company-search'),
                appliedLocation: location,
                appliedFilter: filter,
                hasSearch: hasSearch,
                nameOnly: true,
                onSubmit: search,
              ),
            );
            if (size.maxWidth < 760 ||
                MediaQuery.textScalerOf(context).scale(14) > 18) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [heading, const SizedBox(height: 14), searchBar],
              );
            }
            return Row(
              children: [
                Expanded(child: heading),
                SizedBox(
                  width: size.maxWidth.clamp(720.0, 960.0) * .5,
                  child: searchBar,
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 22),
        if (dartError) const Text('DART 기업정보를 불러오지 못했습니다.'),
        if (dartLoading && query.containsKey('company') && selection == null)
          const LinearProgressIndicator(),
        if (selection != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: returnToResults,
              icon: const BackButtonIcon(),
              label: Text(
                comparisonRoute == null ? '검색 결과로 돌아가기' : '업체 비교로 돌아가기',
              ),
            ),
          ),
        if (defaultProfile != null) ...[
          DartCompanySummary(
            key: ValueKey(defaultProfile.id),
            profile: defaultProfile,
            loadTradeRelations: loadTradeRelations,
          ),
          BuyerContractReviewLink(
            supplierId: defaultProfile.id,
            supplierName: defaultProfile.name,
            field: reviewField(records[defaultProfile.id]!),
          ),
        ] else if (!hasSearch && publicSourceData) ...[
          if (dartLoading)
            const LinearProgressIndicator()
          else if (!dartError)
            const Text('효성아이티엑스(주) 승인 공시를 불러올 수 없습니다. 기업 검색을 이용하세요.'),
        ] else if ((!hasSearch &&
                (includePreviewSamples || profiles.isEmpty)) ||
            selection?.id == buyerLogisticsCompany.id)
          BuyerCompanySummary(
            reportAction: _sampleDashboardDownload(buyerLogisticsCompany),
          )
        else if (selection?.id == logisticsComparisonA.id)
          BuyerCompanySummary(
            companyName: selection!.name,
            reportAction: _sampleDashboardDownload(
              selection,
              comparison: comparison,
            ),
          )
        else if (selection != null && includePreviewSamples)
          BuyerCompanySummary(
            key: ValueKey(selection.id),
            companyName: selection.name,
            data: selection.summary,
            specialty:
                selection.supplier?.expertise ??
                comparison?.work.keys.map((field) => field.label).join(' · '),
            project: selection.supplier?.performance ?? comparison?.project,
            evidence: selection.supplier?.source,
            reportAction: _sampleDashboardDownload(
              selection,
              comparison: comparison,
            ),
          )
        else if (selection != null)
          _OtherCompanySummary(company: selection, comparison: comparison)
        else
          Theme(
            data: searchTheme,
            child: _CompanyResults(
              companies: filter
                  .applyTo(
                    profiles.isNotEmpty && !includePreviewSamples
                        ? profiles.map(BuyerCompanyRecord.fromDart)
                        : records.values,
                  )
                  .toList(),
              onSelect: select,
              onReset: () => search(const BuyerCompanyFilter()),
            ),
          ),
        if (selection != null) ...[
          const SizedBox(height: 20),
          BuyerContractReviewLink(
            supplierId: selection.id,
            supplierName: selection.name,
            field:
                reviewField(selection) ??
                (comparison?.work.length == 1
                    ? comparison!.work.keys.single
                    : null),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: () => context.go(comparisonRoute ?? comparePath),
              child: const Text('업체 비교로 이동'),
            ),
          ),
        ],
        if (!hasSearch &&
            defaultProfile == null &&
            includePreviewSamples &&
            !publicSourceData)
          BuyerContractReviewLink(
            supplierId: buyerLogisticsCompany.id,
            supplierName: buyerLogisticsCompany.name,
            field: RevenueField.logistics,
          ),
      ],
    );
  }
}

class BuyerCompanySearchForm extends StatefulWidget {
  const BuyerCompanySearchForm({
    super.key,
    required this.appliedLocation,
    required this.appliedFilter,
    required this.hasSearch,
    required this.onSubmit,
    this.nameOnly = false,
    this.showOperationFilter = false,
  });

  final Uri appliedLocation;
  final BuyerCompanyFilter appliedFilter;
  final bool hasSearch;
  final bool nameOnly;
  final bool showOperationFilter;
  final ValueChanged<BuyerCompanyFilter> onSubmit;

  @override
  State<BuyerCompanySearchForm> createState() => _CompanySearchFormState();
}

class _CompanySearchFormState extends State<BuyerCompanySearchForm> {
  late final _name = TextEditingController(text: widget.appliedFilter.name);
  late RevenueScale _scale = widget.appliedFilter.scale;
  late RevenueField? _field = widget.appliedFilter.field;
  late RevenueField? _operation = widget.appliedFilter.operation;

  @override
  void didUpdateWidget(covariant BuyerCompanySearchForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.appliedLocation != widget.appliedLocation) {
      final current = widget.appliedFilter;
      _name.text = current.name;
      _scale = current.scale;
      _field = current.field;
      _operation = current.operation;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (_name.text != name) {
      _name.value = TextEditingValue(
        text: name,
        selection: TextSelection.collapsed(offset: name.length),
      );
    }
    widget.onSubmit(
      widget.nameOnly
          ? BuyerCompanyFilter(name: name)
          : BuyerCompanyFilter(
              name: name,
              scale: _scale,
              field: _field,
              operation: _operation,
            ),
    );
  }

  void _reset() {
    _name.clear();
    setState(() {
      _scale = RevenueScale.all;
      _field = null;
      _operation = null;
    });
    if (widget.hasSearch) widget.onSubmit(const BuyerCompanyFilter());
  }

  InputDecoration _decoration(String label) => InputDecoration(
    labelText: label,
    floatingLabelBehavior: FloatingLabelBehavior.always,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(9)),
  );

  @override
  Widget build(BuildContext context) {
    if (widget.nameOnly) {
      final edge = OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFD9E1EB)),
      );
      return Row(
        children: [
          Expanded(
            child: TextField(
              key: const ValueKey('buyer-company-name'),
              controller: _name,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _submit(),
              style: const TextStyle(fontSize: 15),
              decoration: InputDecoration(
                labelText: '기업 검색',
                hintText: '회사명 입력',
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                prefixIcon: const Icon(Icons.search_rounded, size: 21),
                suffixIcon: ValueListenableBuilder(
                  valueListenable: _name,
                  builder: (context, value, _) =>
                      value.text.isEmpty && !widget.hasSearch
                      ? const SizedBox.shrink()
                      : IconButton(
                          tooltip: '초기화',
                          onPressed: _reset,
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                ),
                enabledBorder: edge,
                focusedBorder: edge.copyWith(
                  borderSide: BorderSide(
                    color: Theme.of(context).colorScheme.primary,
                    width: 1.6,
                  ),
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                isDense: true,
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(onPressed: _submit, child: const Text('검색')),
        ],
      );
    }
    final titleStyle = Theme.of(context).textTheme.titleMedium
        ?.copyWith(color: summaryText, fontWeight: FontWeight.w700);
    return Panel(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text('기업 검색', style: titleStyle),
                ),
              ),
              TextButton(onPressed: _reset, child: const Text('초기화')),
            ],
          ),
          const SizedBox(height: 6),
          LayoutBuilder(
            builder: (context, constraints) {
              final nameInput = TextField(
                key: const ValueKey('buyer-company-name'),
                controller: _name,
                textInputAction: TextInputAction.search,
                decoration: _decoration('회사명').copyWith(hintText: '회사명 입력'),
                onSubmitted: (_) => _submit(),
              );
              final scaleFilter = DropdownButtonFormField<RevenueScale>(
                key: const ValueKey('buyer-revenue-scale'),
                initialValue: _scale,
                isExpanded: true,
                decoration: _decoration('매출규모'),
                items: [
                  for (final scale in RevenueScale.values)
                    DropdownMenuItem(value: scale, child: Text(scale.label)),
                ],
                onChanged: (value) => setState(() => _scale = value!),
              );
              final fieldFilter = DropdownButtonFormField<RevenueField>(
                key: const ValueKey('buyer-revenue-field'),
                initialValue: _field,
                isExpanded: true,
                decoration: _decoration('매출포지션'),
                items: [
                  const DropdownMenuItem(child: Text('전체')),
                  for (final field in RevenueField.values)
                    DropdownMenuItem(value: field, child: Text(field.label)),
                ],
                onChanged: (value) => setState(() => _field = value),
              );
              final submitButton = FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.search, size: 19),
                label: const Text('검색'),
              );
              final operationFilter = DropdownButtonFormField<RevenueField>(
                key: ValueKey((
                  'buyer-operation-field',
                  widget.appliedFilter.operation,
                  _operation,
                )),
                initialValue: _operation,
                isExpanded: true,
                decoration: _decoration('업무 분야'),
                items: [
                  const DropdownMenuItem(child: Text('모든업무분야')),
                  for (final field in RevenueField.values)
                    if (field != RevenueField.staffing)
                      DropdownMenuItem(
                        value: field,
                        child: Text(field.label.replaceAll(' ', '')),
                      ),
                ],
                onChanged: (value) => setState(() => _operation = value),
              );
              const gap = 12.0;
              final filters = [
                (nameInput, 11),
                if (!widget.nameOnly) ...[
                  (scaleFilter, 12),
                  (fieldFilter, 9),
                  if (widget.showOperationFilter) (operationFilter, 9),
                ],
              ];
              if (constraints.maxWidth >= 640) {
                return Row(
                  children: [
                    for (final (filter, flex) in filters) ...[
                      Expanded(flex: flex, child: filter),
                      const SizedBox(width: gap),
                    ],
                    submitButton,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (filter, _) in filters) ...[
                    filter,
                    const SizedBox(height: gap),
                  ],
                  submitButton,
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CompanyResults extends StatelessWidget {
  const _CompanyResults({
    required this.companies,
    required this.onSelect,
    required this.onReset,
  });

  final List<BuyerCompanyRecord> companies;
  final ValueChanged<BuyerCompanyRecord> onSelect;
  final VoidCallback onReset;

  String _share(BuyerCompanyRecord company) {
    final verified = [
      for (final field in company.fieldRevenues.keys)
        if (company.revenueShare(field) case final share?)
          '${field.label} ${summaryWholeNumber(share)}%',
    ];
    return verified.isEmpty ? '분야별 매출 비중 미확인' : verified.join(' · ');
  }

  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          header: true,
          liveRegion: true,
          child: Text(
            '검색 결과 ${companies.length}건',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(color: summaryText, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 10),
        if (companies.isEmpty) ...[
          const Text('조건에 맞는 기업이 없습니다'),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: onReset, child: const Text('조건 초기화')),
          ),
        ] else
          for (final company in companies) ...[
            const Divider(height: 1),
            Semantics(
              key: ValueKey(company.id),
              container: true,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                title: Text(
                  company.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Wrap(
                  spacing: 12,
                  children: [
                    Text(company.referenceSalesLabel),
                    Text(_share(company)),
                    if (company.isCatalog)
                      Text(
                        company.operationalFields.isEmpty
                            ? '공시 기반 정보'
                            : '공시 기반 정보 · ${company.operationalFields.map((field) => field.label).join(', ')}',
                      ),
                  ],
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => onSelect(company),
              ),
            ),
          ],
      ],
    ),
  );
}

class _OtherCompanySummary extends StatelessWidget {
  const _OtherCompanySummary({required this.company, this.comparison});
  final BuyerCompanyRecord company;
  final ComparisonCompany? comparison;

  @override
  Widget build(BuildContext context) {
    final supplier = company.supplier;
    final work = comparison?.work.values.expand((items) => items).join('·');
    final shares = [
      for (final field in company.fieldRevenues.keys)
        if (company.revenueShare(field) case final share?)
          '${field.label} ${summaryWholeNumber(share)}%',
    ];
    return CompanySummaryDashboard(
      data: company.summary,
      wholeNumbers: true,
      workspaceOverview: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const StatusLabel('샘플 · 가상 데이터'),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Semantics(
                header: true,
                child: Text(
                  company.name,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              _sampleDashboardDownload(company, comparison: comparison),
            ],
          ),
          Text('전문 업무 · ${supplier?.expertise ?? work ?? '미확인'}'),
          Text(
            '수행 사례 · ${supplier?.performance ?? comparison?.project ?? '미확인'}',
          ),
          Text(
            shares.isEmpty
                ? '분야별 매출 비중 미확인'
                : '분야별 매출 비중 · ${shares.join(' / ')}',
          ),
        ],
      ),
    );
  }
}

Widget _sampleDashboardDownload(
  BuyerCompanyRecord company, {
  ComparisonCompany? comparison,
}) => PdfDownloadButton(
  key: ValueKey(('company-pdf', company.id)),
  report: () {
    final isLogisticsSample = identical(company.summary, companySummarySample);
    final periods = company.summary.years;
    final specialty =
        company.supplier?.expertise ??
        comparison?.work.values.expand((items) => items).join('·') ??
        (isLogisticsSample ? '물류 운영 아웃소싱' : '미확인');
    final project =
        company.supplier?.performance ??
        comparison?.project ??
        (isLogisticsSample ? '물류센터 2곳 · 12개월 · 입고 검수·피킹·포장' : '미확인');
    return PdfReport(
      title: '기업정보 대시보드',
      subject: company.name,
      sections: [
        PdfReportSection(
          '기업 개요 · 샘플 · 가상 데이터',
          paragraphs: [
            '전문 업무 · $specialty',
            '대표 수행 사례 · $project',
            '확인 근거 · ${company.supplier?.source ?? '체험용 가상 데이터'}',
          ],
        ),
        PdfReportSection(
          '연도별 재무',
          paragraphs: [if (periods.isEmpty) '연도별 재무 자료 미확인'],
          columns: periods.isEmpty
              ? []
              : ['회계연도', '매출액 (억 원)', '영업이익 (억 원)', '유동비율 (%)'],
          rows: [
            for (final period in periods)
              [
                '${period.year}년',
                for (final value in [
                  period.revenue,
                  period.operatingProfit,
                  period.currentRatio,
                ])
                  value == null ? '미확인' : summaryWholeNumber(value),
              ],
          ],
        ),
        PdfReportSection(
          '분야별 매출',
          paragraphs: [
            if (company.fieldRevenues.isEmpty) '분야별 매출 미확인',
            for (final entry in company.fieldRevenues.entries)
              [
                '${entry.key.label} · ${entry.value.year}년 · ${summaryWholeNumber(entry.value.amount)}억 원',
                if (company.revenueShare(entry.key) case final share?)
                  '${summaryWholeNumber(share)}%',
              ].join(' · '),
          ],
        ),
        if (company.summary.assessmentDetail case final detail?)
          PdfReportSection('종합 의견', paragraphs: [detail]),
      ],
    );
  },
);
