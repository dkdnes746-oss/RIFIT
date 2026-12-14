import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../company_summary/buyer_company_catalog.dart';
import '../company_summary/buyer_comparison.dart';
import '../company_summary/dashboard.dart';
import '../data/buyer_showroom.dart';
import 'app.dart' show PageHeading, PageSurface, Panel;
import 'browser_back_stub.dart'
    if (dart.library.js_interop) 'browser_back_web.dart';
import 'workspace_reading.dart';

extension BuyerCompanyLocation on Uri {
  Uri get removeCompanySelection => replace(
    queryParameters: {...queryParameters, 'search': '1'}..remove('company'),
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
  });

  final String comparePath;
  final Uri location;

  @override
  Widget build(BuildContext context) {
    final query = location.queryParameters;
    final filter = BuyerCompanyFilter.fromQuery(query);
    final hasSearch = query['search'] == '1' || query.containsKey('company');
    final comparisonRoute = comparisonReturnPath(location);
    final companyId = query['company'];
    final comparison = companyId == null
        ? null
        : showroomCompany(companyId).comparable;
    final selection = comparison?.company;
    final tasks = comparison?.work.values.expand((items) => items).join(' · ');
    final searchTheme = buyerSearchTheme(context);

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

    return PageSurface(
      children: [
        const PageHeading(
          '기업정보 대시보드',
          '업체의 전문 업무, 유사 수행 실적, 재무 요약과 확인 근거를 살펴보세요.',
        ),
        Theme(
          data: searchTheme,
          child: BuyerCompanySearchForm(
            key: const ValueKey('buyer-company-search'),
            appliedLocation: location,
            appliedFilter: filter,
            hasSearch: hasSearch,
            onSubmit: search,
          ),
        ),
        const SizedBox(height: 16),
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
        if (!hasSearch)
          const BuyerCompanySummary()
        else if (selection != null)
          BuyerCompanySummary(
            key: ValueKey(selection.id),
            company: selection,
            specialty: tasks?.isNotEmpty == true ? tasks : null,
            project: comparison?.project,
          )
        else
          Theme(
            data: searchTheme,
            child: _CompanyResults(
              companies: filter.applyTo(buyerCompanyCatalog).toList(),
              field: filter.field,
              onSelect: select,
              onReset: () => search(const BuyerCompanyFilter()),
            ),
          ),
        if (!hasSearch || selection != null) ...[
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: () => context.go(comparisonRoute ?? comparePath),
              child: const Text('업체 비교로 이동'),
            ),
          ),
        ],
        if (!hasSearch) ...[
          const SizedBox(height: 24),
          const WorkspaceReading(),
        ],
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
  });

  final Uri appliedLocation;
  final BuyerCompanyFilter appliedFilter;
  final bool hasSearch;
  final ValueChanged<BuyerCompanyFilter> onSubmit;

  @override
  State<BuyerCompanySearchForm> createState() => _CompanySearchFormState();
}

class _CompanySearchFormState extends State<BuyerCompanySearchForm> {
  late final _name = TextEditingController(text: widget.appliedFilter.name);
  late RevenueScale _scale = widget.appliedFilter.scale;
  late RevenueField? _field = widget.appliedFilter.field;

  @override
  void didUpdateWidget(covariant BuyerCompanySearchForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.appliedLocation != widget.appliedLocation) {
      final current = widget.appliedFilter;
      _name.text = current.name;
      _scale = current.scale;
      _field = current.field;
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
      BuyerCompanyFilter(name: name, scale: _scale, field: _field),
    );
  }

  void _reset() {
    _name.clear();
    setState(() {
      _scale = RevenueScale.all;
      _field = null;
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
              const gap = 12.0;
              if (constraints.maxWidth >= 640) {
                return Row(
                  children: [
                    Expanded(flex: 11, child: nameInput),
                    const SizedBox(width: gap),
                    Expanded(flex: 12, child: scaleFilter),
                    const SizedBox(width: gap),
                    Expanded(flex: 9, child: fieldFilter),
                    const SizedBox(width: gap),
                    submitButton,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  nameInput,
                  const SizedBox(height: gap),
                  scaleFilter,
                  const SizedBox(height: gap),
                  fieldFilter,
                  const SizedBox(height: gap),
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
    required this.field,
    required this.onSelect,
    required this.onReset,
  });

  final List<BuyerCompanyRecord> companies;
  final RevenueField? field;
  final ValueChanged<BuyerCompanyRecord> onSelect;
  final VoidCallback onReset;

  String _share(BuyerCompanyRecord company) {
    final selected = field;
    final fields = selected == null ? company.fieldRevenues.keys : [selected];
    final verified = [
      for (final field in fields)
        if (company.revenueShare(field) case final share?)
          '${field.label} ${summaryNumber(share)}%',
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
        if (companies.isNotEmpty && companies.every((company) => company.summary.isSample))
          const Text('체험용 예시 기업', style: TextStyle(color: summarySecondary)),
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
                    Text(
                      '${company.referenceYear.year}년 전체 매출 '
                      '${switch (company.referenceYear.revenue) {
                        final revenue? => '${summaryNumber(revenue)}억 원',
                        null => '미확인',
                      }}',
                    ),
                    Text(_share(company)),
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
