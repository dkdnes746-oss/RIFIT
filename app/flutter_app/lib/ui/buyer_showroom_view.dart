import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../company_summary/buyer_company_catalog.dart';
import '../data/buyer_favorites.dart';
import '../data/buyer_showroom.dart';
import 'app.dart' show PageHeading, PageSurface, Panel, StatusLabel;
import 'browser_back_stub.dart'
    if (dart.library.js_interop) 'browser_back_web.dart';
import 'buyer_companies_view.dart' show buyerSearchTheme;

const _navy = Color(0xFF17365D);
const _blue = Color(0xFF2563EB);
const _note = Color(0xFF506681);
const _notice = '이 공간은 유료 홍보 전용이며, 리핏의 업체 추천이나 검증과 무관합니다.';

class BuyerShowroomView extends StatefulWidget {
  const BuyerShowroomView({
    super.key,
    required this.location,
    required this.favorites,
    this.promotionId,
    this.subscriptionLimitsApplied = true,
  });

  final Uri location;
  final BuyerFavorites favorites;
  final String? promotionId;
  final bool subscriptionLimitsApplied;

  @override
  State<BuyerShowroomView> createState() => _BuyerShowroomViewState();
}

class _BuyerShowroomViewState extends State<BuyerShowroomView> {
  late final TextEditingController _keyword;
  Timer? _boundary;

  ShowroomFilter get _filter => ShowroomFilter.fromLocation(widget.location);

  @override
  void initState() {
    super.initState();
    _keyword = TextEditingController(text: _filter.keyword);
    _scheduleRefresh();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(widget.favorites.load());
    });
  }

  @override
  void didUpdateWidget(BuyerShowroomView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = ShowroomFilter.fromLocation(oldWidget.location).keyword;
    if (previous != _filter.keyword) _keyword.text = _filter.keyword;
  }

  void _scheduleRefresh() {
    final now = DateTime.now();
    final boundaries = [
      for (final entry in buyerShowroomSamples) ...[
        if (entry.startsAt.isAfter(now)) entry.startsAt,
        if (entry.expiresAt.isAfter(now)) entry.expiresAt,
      ],
    ]..sort();
    if (boundaries.isEmpty) return;
    final remaining = boundaries.first.difference(now);
    const maxDelay = Duration(days: 7);
    _boundary = Timer(remaining > maxDelay ? maxDelay : remaining, () {
      if (!mounted) return;
      setState(() {});
      _scheduleRefresh();
    });
  }

  @override
  void dispose() {
    _boundary?.cancel();
    _keyword.dispose();
    super.dispose();
  }

  void _search(RevenueField? field) => context.go(
    ShowroomFilter(keyword: _keyword.text, field: field).location().toString(),
  );

  void _clear() {
    _keyword.clear();
    context.go(buyerShowroomPath);
  }

  void _returnToList() {
    final destination = _filter.location().toString();
    if (!backInBrowser(expectedLocation: destination)) {
      Router.neglect(context, () => context.go(destination));
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final id = widget.promotionId;
    final promotion = id == null
        ? null
        : buyerShowroomSamples.where((entry) => entry.id == id).firstOrNull;
    return Theme(
      data: buyerSearchTheme(context),
      child: ListenableBuilder(
        listenable: widget.favorites,
        builder: (context, _) => id == null
            ? _list(now)
            : _PromotionDetail(
                promotion: promotion,
                active: promotion?.activeAt(now) ?? false,
                favorites: widget.favorites,
                onBack: _returnToList,
              ),
      ),
    );
  }

  Widget _list(DateTime now) {
    final filter = _filter;
    final results = filter.results(buyerShowroomSamples, now);
    return PageSurface(
      children: [
        const PageHeading(
          buyerShowroomLabel,
          '업무 분야별 공급기업의 서비스와 운영 사례를 살펴보세요.',
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFFEAF1FB),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFD8E4F6)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline, size: 18, color: _navy),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    widget.subscriptionLimitsApplied
                        ? _notice
                        : '공급기업이 제공한 홍보 자료이며, 리핏의 업체 추천이나 검증과 무관합니다.',
                    style: const TextStyle(color: _navy),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Panel(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('showroom-search'),
                      controller: _keyword,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _search(filter.field),
                      decoration: const InputDecoration(
                        labelText: '기업명·서비스 키워드',
                        hintText: '예: 물류, 피킹',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => _search(filter.field),
                    child: const Text('검색'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 7,
                runSpacing: 5,
                children: [
                  for (final field in [null, ...showroomFields.keys])
                    ChoiceChip(
                      key: ValueKey('showroom-field-${field?.name ?? 'all'}'),
                      label: Text(showroomFields[field] ?? '전체'),
                      selected: filter.field == field,
                      onSelected: (_) => _search(field),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 21),
        if (widget.favorites.loadFailed) _FavoriteLoadWarning(widget.favorites),
        Semantics(
          liveRegion: true,
          child: Text(
            '홍보 ${results.length}건',
            style: const TextStyle(color: _navy, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 10),
        if (results.isEmpty)
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '조건에 맞는 홍보가 없습니다',
                  style: TextStyle(color: _navy, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                const Text('분야를 바꾸거나 검색어를 확인해 보세요.'),
                const SizedBox(height: 12),
                OutlinedButton(onPressed: _clear, child: const Text('초기화')),
              ],
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
              final width = constraints.maxWidth / scale;
              final columns = width >= 960 ? 3 : (width >= 610 ? 2 : 1);
              final cardWidth = (width - (columns - 1) * 14) / columns;
              return GridView.builder(
                primary: false,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 14,
                  mainAxisExtent:
                      308 +
                      (cardWidth < 340 ? 60 : 0) +
                      (scale - 1).clamp(0, 3).toDouble() * 210,
                ),
                itemCount: results.length,
                itemBuilder: (context, index) {
                  final promotion = results[index];
                  return _PromotionCard(
                    key: ValueKey('showroom-card-${promotion.id}'),
                    promotion: promotion,
                    favorites: widget.favorites,
                    onOpen: () => context.go(
                      filter.location(promotionId: promotion.id).toString(),
                    ),
                  );
                },
              );
            },
          ),
      ],
    );
  }
}

class _PromotionCard extends StatelessWidget {
  const _PromotionCard({
    super.key,
    required this.promotion,
    required this.favorites,
    required this.onOpen,
  });
  final BuyerPromotion promotion;
  final BuyerFavorites favorites;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => Panel(
    card: true,
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const StatusLabel('유료 홍보', accent: true),
        const SizedBox(height: 9),
        _ShowroomHeading(promotion.company),
        const SizedBox(height: 3),
        Text(
          '전문 분야 · ${promotion.fieldLabel}',
          style: const TextStyle(color: _note, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 7),
        Text(
          promotion.caseTitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          promotion.serviceSummary,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const Spacer(),
        const Divider(height: 15),
        Text(
          '샘플 사례 · ${promotion.scale} · ${promotion.duration}',
          style: const TextStyle(color: _note, fontSize: 13),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            OutlinedButton.icon(
              key: ValueKey('open-promotion-${promotion.id}'),
              onPressed: onOpen,
              icon: const Icon(Icons.arrow_forward, size: 17),
              iconAlignment: IconAlignment.end,
              label: const Text('홍보 상세 보기'),
            ),
            _FavoriteButton(promotion: promotion, favorites: favorites),
          ],
        ),
      ],
    ),
  );
}

class _PromotionDetail extends StatelessWidget {
  const _PromotionDetail({
    required this.promotion,
    required this.active,
    required this.favorites,
    required this.onBack,
  });

  final BuyerPromotion? promotion;
  final bool active;
  final BuyerFavorites favorites;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final entry = promotion;
    return PageSurface(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: onBack,
            icon: const BackButtonIcon(),
            label: const Text('홍보관 목록'),
          ),
        ),
        const SizedBox(height: 8),
        if (favorites.loadFailed) _FavoriteLoadWarning(favorites),
        if (entry == null || !active)
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ShowroomHeading(entry == null ? '홍보를 찾을 수 없습니다' : '종료된 홍보입니다'),
                const SizedBox(height: 6),
                const Text('현재 열려 있는 홍보는 홍보관 목록에서 확인할 수 있습니다.'),
                if (entry?.companyDashboard case final company?) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () => context.go(company.toString()),
                    icon: const Icon(Icons.business_outlined, size: 18),
                    label: const Text('기업정보 보기'),
                  ),
                ],
              ],
            ),
          )
        else ...[
          Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const StatusLabel('유료 홍보 · 공급기업 제공', accent: true),
              _FavoriteButton(promotion: entry, favorites: favorites),
            ],
          ),
          const SizedBox(height: 8),
          PageHeading(entry.company, entry.serviceSummary),
          LayoutBuilder(
            builder: (context, constraints) {
              final figure = _CaseFigure(entry);
              final summary = _CaseSummary(entry);
              if (constraints.maxWidth < 720) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [figure, const SizedBox(height: 16), summary],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: figure),
                  const SizedBox(width: 16),
                  Expanded(child: summary),
                ],
              );
            },
          ),
        ],
      ],
    );
  }
}

class _FavoriteButton extends StatelessWidget {
  const _FavoriteButton({required this.promotion, required this.favorites});

  final BuyerPromotion promotion;
  final BuyerFavorites favorites;

  @override
  Widget build(BuildContext context) {
    if (!favorites.available) return const SizedBox.shrink();
    final companyId = promotion.companyId;
    final saved = favorites.contains(companyId);
    return OutlinedButton.icon(
      key: ValueKey('showroom-favorite-${promotion.id}'),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        foregroundColor: saved ? _blue : _navy,
        backgroundColor: saved ? const Color(0xFFEAF1FB) : null,
      ),
      onPressed: favorites.canToggle(companyId)
          ? () async {
              if (await favorites.toggle(companyId) || !context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('찜을 변경하지 못했습니다. 다시 시도하세요.')),
              );
            }
          : null,
      icon: Icon(saved ? Icons.favorite : Icons.favorite_border, size: 18),
      label: Text(saved ? '찜한 기업' : '찜하기'),
    );
  }
}

class _FavoriteLoadWarning extends StatelessWidget {
  const _FavoriteLoadWarning(this.favorites);
  final BuyerFavorites favorites;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Text('찜 상태를 불러오지 못했습니다.'),
        TextButton(onPressed: favorites.load, child: const Text('다시 시도')),
      ],
    ),
  );
}

class _CaseSummary extends StatelessWidget {
  const _CaseSummary(this.entry);
  final BuyerPromotion entry;

  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _ShowroomHeading('대표 운영 사례'),
        const SizedBox(height: 6),
        Text(
          entry.caseTitle,
          style: const TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w700,
            color: _navy,
          ),
        ),
        const SizedBox(height: 5),
        const Text('샘플 · 가상 운영 사례', style: TextStyle(color: _note)),
        const Divider(height: 28),
        const _ShowroomHeading('실제 수행한 업무'),
        const SizedBox(height: 5),
        Text(entry.tasks.join(' · ')),
        const SizedBox(height: 16),
        const _ShowroomHeading('운영 규모·기간'),
        const SizedBox(height: 5),
        Text('${entry.scale} · ${entry.duration}'),
        const SizedBox(height: 16),
        const _ShowroomHeading('제공 서비스'),
        const SizedBox(height: 6),
        for (final service in entry.services)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.check, color: _blue, size: 17),
                const SizedBox(width: 7),
                Expanded(child: Text(service)),
              ],
            ),
          ),
        if (entry.companyDashboard case final dashboard?) ...[
          const Divider(height: 28),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () => context.go(dashboard.toString()),
              icon: const Icon(Icons.business_outlined, size: 19),
              label: const Text('기업요약 보기'),
            ),
          ),
        ],
      ],
    ),
  );
}

class _CaseFigure extends StatelessWidget {
  const _CaseFigure(this.entry);
  final BuyerPromotion entry;

  List<IconData> get _symbols => switch (entry.field) {
    RevenueField.logistics => [
      Icons.inventory_2_outlined,
      Icons.playlist_add_check,
      Icons.local_shipping_outlined,
    ],
    RevenueField.manufacturing => [
      Icons.view_in_ar_outlined,
      Icons.precision_manufacturing_outlined,
      Icons.fact_check_outlined,
    ],
    RevenueField.retail => [
      Icons.inventory_2_outlined,
      Icons.storefront_outlined,
      Icons.inventory_outlined,
    ],
    RevenueField.contactCenter => [
      Icons.inbox_outlined,
      Icons.headset_mic_outlined,
      Icons.fact_check_outlined,
    ],
    RevenueField.facilities => [
      Icons.apartment_outlined,
      Icons.cleaning_services_outlined,
      Icons.assignment_outlined,
    ],
    _ => [
      Icons.assistant_direction_outlined,
      Icons.support_agent_outlined,
      Icons.folder_open_outlined,
    ],
  };

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: '샘플 사례 삽화. ${entry.tasks.join(', ')}',
    child: ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xFFEAF2FC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFD8E4F6)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const StatusLabel('샘플 · 사례 삽화'),
              const SizedBox(height: 12),
              Text(
                entry.fieldLabel,
                style: const TextStyle(
                  color: _navy,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 18),
              LayoutBuilder(
                builder: (context, width) {
                  final cell = (width.maxWidth - 20) / 3;
                  final symbols = _symbols;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final (index, task) in entry.tasks.indexed)
                        SizedBox(
                          width: cell,
                          child: Column(
                            children: [
                              Container(
                                width: double.infinity,
                                height: 82,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF8FBFF),
                                  border: Border.all(
                                    color: const Color(0xFFD3E2F8),
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  symbols.elementAtOrNull(index) ??
                                      Icons.work_outline,
                                  color: _blue,
                                  size: 39,
                                ),
                              ),
                              const SizedBox(height: 7),
                              Text(
                                task,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: _navy,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 14),
              Text(entry.caseTitle, style: const TextStyle(color: _note)),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ShowroomHeading extends StatelessWidget {
  const _ShowroomHeading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(color: _navy, fontWeight: FontWeight.w800),
    ),
  );
}
