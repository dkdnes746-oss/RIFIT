import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../company_summary/buyer_company_catalog.dart';
import '../data/buyer_favorites.dart';
import '../data/buyer_showroom.dart';
import '../data/showroom_profile.dart';
import 'app.dart' show PageHeading, PageSurface, Panel, StatusLabel;
import 'browser_back_stub.dart'
    if (dart.library.js_interop) 'browser_back_web.dart';
import 'buyer_companies_view.dart' show buyerSearchTheme;
import 'showroom_video_stub.dart'
    if (dart.library.js_interop) 'showroom_video_web.dart';

const _navy = Color(0xFF17365D);
const _blue = Color(0xFF2563EB);
const _note = Color(0xFF506681);
const _notice = '공급기업이 제공한 홍보 자료이며, 리핏의 업체 추천이나 검증과 무관합니다.';
const _burgundy = Color(0xFF60223C);
const _wine = Color(0xFF371728);

class BuyerShowroomView extends StatefulWidget {
  const BuyerShowroomView({
    super.key,
    required this.location,
    required this.favorites,
    this.promotionId,
    this.store,
    this.includeReviewVideos = false,
  });

  final Uri location;
  final BuyerFavorites favorites;
  final String? promotionId;
  final ShowroomProfileStore? store;
  final bool includeReviewVideos;

  @override
  State<BuyerShowroomView> createState() => _BuyerShowroomViewState();
}

class _BuyerShowroomViewState extends State<BuyerShowroomView> {
  late final TextEditingController _keyword;
  Timer? _boundary;
  late Future<List<BuyerPromotion>> _catalog;

  ShowroomFilter get _filter => ShowroomFilter.fromLocation(widget.location);

  @override
  void initState() {
    super.initState();
    _keyword = TextEditingController(text: _filter.keyword);
    _catalog = _loadCatalog();
    _scheduleRefresh();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(widget.favorites.load());
    });
  }

  Future<List<BuyerPromotion>> _loadCatalog() async => [
    ...buyerShowroomSamples,
    if (widget.includeReviewVideos) ...await loadShowroomQaVideos(),
    ...await widget.store?.published() ?? const [],
  ];

  void _refresh() => setState(() => _catalog = _loadCatalog());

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
    return Theme(
      data: buyerSearchTheme(context),
      child: ListenableBuilder(
        listenable: widget.favorites,
        builder: (context, _) => FutureBuilder<List<BuyerPromotion>>(
          future: _catalog,
          builder: (context, snapshot) {
            final entries = snapshot.data ?? buyerShowroomSamples;
            final loading = snapshot.connectionState == ConnectionState.waiting;
            final promotion = entries
                .where((entry) => entry.id == id)
                .firstOrNull;
            if (id == null) {
              return LayoutBuilder(
                builder: (context, constraints) {
                  final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
                  return _list(
                    now,
                    entries,
                    loading,
                    snapshot.hasError,
                    twoColumns: constraints.maxWidth >= 708 * scale,
                  );
                },
              );
            }
            if (promotion == null && loading) {
              return const Center(child: CircularProgressIndicator());
            }
            if (promotion == null && snapshot.hasError) {
              return Center(
                child: OutlinedButton(
                  onPressed: _refresh,
                  child: const Text('홍보 다시 불러오기'),
                ),
              );
            }
            return _PromotionDetail(
              promotion: promotion,
              active: promotion?.activeAt(now) ?? false,
              favorites: widget.favorites,
              onBack: _returnToList,
              onMedia: () =>
                  showIntroduction(context, promotion!, store: widget.store),
            );
          },
        ),
      ),
    );
  }

  Widget _list(
    DateTime now,
    List<BuyerPromotion> entries,
    bool loading,
    bool failed, {
    required bool twoColumns,
  }) {
    final filter = _filter;
    final results = filter.results(entries, now);
    final columns = twoColumns ? 2 : 1;
    Widget card(BuyerPromotion promotion) => BuyerPromotionCard(
      key: ValueKey('showroom-card-${promotion.id}'),
      promotion: promotion,
      favorites: widget.favorites,
      onMedia: () => showIntroduction(context, promotion, store: widget.store),
      onOpen: () =>
          context.go(filter.location(promotionId: promotion.id).toString()),
    );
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
                const Expanded(
                  child: Text(_notice, style: TextStyle(color: _navy)),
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
        if (loading &&
            (widget.store != null ||
                (widget.includeReviewVideos && showroomQaEnabled)))
          const LinearProgressIndicator(semanticsLabel: '홍보를 불러오는 중'),
        if (failed)
          ListTile(
            title: const Text('추가 홍보를 불러오지 못했습니다.'),
            trailing: TextButton(
              onPressed: _refresh,
              child: const Text('다시 시도'),
            ),
          ),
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
          for (var index = 0; index < results.length; index += columns)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                spacing: 14,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: card(results[index])),
                  if (twoColumns)
                    Expanded(
                      child: index + 1 < results.length
                          ? card(results[index + 1])
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
      ],
    );
  }
}

class BuyerPromotionCard extends StatelessWidget {
  const BuyerPromotionCard({
    super.key,
    required this.promotion,
    required this.onMedia,
    this.favorites,
    this.onOpen,
  });

  final BuyerPromotion promotion;
  final BuyerFavorites? favorites;
  final VoidCallback onMedia;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final hasVideo = promotion.hasVideo;
    final mediaLabel = hasVideo ? '영상 보기' : '기업소개 보기';
    final accent = switch ((promotion.companyId, promotion.field)) {
      ('dart-00414850', _) => const Color(0xFF244A78),
      ('dart-00372873', _) => const Color(0xFF22604F),
      ('dart-00372882', _) => _burgundy,
      (_, RevenueField.logistics) => const Color(0xFF3C5577),
      (_, RevenueField.manufacturing) => const Color(0xFF7A4530),
      (_, RevenueField.retail) => const Color(0xFF675125),
      (_, RevenueField.contactCenter) => const Color(0xFF584573),
      (_, RevenueField.facilities) => const Color(0xFF2C5F64),
      _ => const Color(0xFF4B6333),
    };
    final surface = Color.lerp(Colors.white, accent, 0.045)!;
    final backdrop = Color.lerp(accent, const Color(0xFF181624), 0.52)!;
    final thumbnail = Ink(
      decoration: BoxDecoration(
        color: backdrop,
        borderRadius: BorderRadius.circular(10),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onMedia,
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (promotion.posterUrl case final poster?)
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.network(
                    poster,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                )
              else
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 68, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          promotion.fieldLabel,
                          style: const TextStyle(color: Color(0xFFE9E4EF)),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          hasVideo
                              ? promotion.company
                              : promotion.introduction.first.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 23,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (hasVideo)
                Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: backdrop.withValues(alpha: 0.85),
                      shape: BoxShape.circle,
                    ),
                    child: const Padding(
                      padding: EdgeInsets.all(10),
                      child: Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                  ),
                )
              else
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      child: Text(
                        '${promotion.introduction.length}장',
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    final heading = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                promotion.company,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const StatusLabel('기업 홍보'),
                  Text(
                    promotion.fieldLabel,
                    style: const TextStyle(color: _note),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (favorites case final saved? when saved.available)
          _FavoriteButton(
            promotion: promotion,
            favorites: saved,
            cardAccent: accent,
          ),
      ],
    );
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (promotion.isRefitSample) ...[
          Text(
            refitShowroomSampleLabel,
            style: TextStyle(
              color: accent,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 7),
        ],
        Text(promotion.serviceSummary, style: const TextStyle(color: _note)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            FilledButton.icon(
              key: ValueKey('showroom-media-${promotion.id}'),
              onPressed: onMedia,
              style: FilledButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: Colors.white,
              ),
              icon: Icon(
                hasVideo
                    ? Icons.play_arrow_rounded
                    : Icons.view_carousel_outlined,
              ),
              label: Text(mediaLabel),
            ),
            if (onOpen != null)
              TextButton(
                key: ValueKey('open-promotion-${promotion.id}'),
                onPressed: onOpen,
                child: const Text('홍보 상세 보기'),
              ),
          ],
        ),
      ],
    );
    return Material(
      color: surface,
      elevation: 1,
      shadowColor: accent.withValues(alpha: 0.25),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: accent.withValues(alpha: 0.66), width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            thumbnail,
            const SizedBox(height: 10),
            heading,
            const SizedBox(height: 8),
            details,
          ],
        ),
      ),
    );
  }
}

Future<void> showIntroduction(
  BuildContext context,
  BuyerPromotion promotion, {
  ShowroomProfileStore? store,
  bool draft = false,
}) async {
  final video = promotion.companyVideo
      ? store?.video(promotion, draft: draft)
      : null;
  await showDialog<void>(
    context: context,
    builder: (context) =>
        _IntroductionDialog(promotion: promotion, video: video),
  );
}

class _IntroductionDialog extends StatefulWidget {
  const _IntroductionDialog({required this.promotion, this.video});

  final BuyerPromotion promotion;
  final Future<PromotionVideo>? video;

  @override
  State<_IntroductionDialog> createState() => _IntroductionDialogState();
}

class _IntroductionDialogState extends State<_IntroductionDialog> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final promotion = widget.promotion;
    final slides = promotion.introduction;
    return Dialog(
      insetPadding: const EdgeInsets.all(14),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      promotion.company,
                      style: const TextStyle(
                        color: _wine,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '닫기',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              if (promotion.isRefitSample)
                const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: Text(
                    refitShowroomSampleLabel,
                    style: TextStyle(
                      color: _burgundy,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              if (promotion.hasVideo)
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: promotion.videoUrl != null
                      ? showroomVideo(
                          url: promotion.videoUrl,
                          captionsUrl: promotion.captionsUrl,
                        )
                      : FutureBuilder<PromotionVideo>(
                          future: widget.video,
                          builder: (context, snapshot) {
                            if (snapshot.data case final video?) {
                              return showroomVideo(
                                bytes: video.bytes,
                                captions: video.captions,
                              );
                            }
                            if (snapshot.connectionState ==
                                ConnectionState.waiting) {
                              return const Center(
                                child: CircularProgressIndicator(),
                              );
                            }
                            return const Center(child: Text('영상을 불러오지 못했습니다.'));
                          },
                        ),
                )
              else ...[
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _ShowroomHeading(slides[_index].title),
                      const SizedBox(height: 12),
                      Text(slides[_index].body),
                    ],
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: _index > 0
                          ? () => setState(() => _index--)
                          : null,
                      child: const Text('이전'),
                    ),
                    Text('${_index + 1} / ${slides.length}장'),
                    TextButton(
                      onPressed: _index + 1 < slides.length
                          ? () => setState(() => _index++)
                          : null,
                      child: const Text('다음'),
                    ),
                  ],
                ),
              ],
              if (promotion.sourceUrl case final source?)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => launchUrl(
                      Uri.parse(source),
                      mode: LaunchMode.externalApplication,
                    ),
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: Text(promotion.sourceLabel ?? '공식 출처'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PromotionDetail extends StatelessWidget {
  const _PromotionDetail({
    required this.promotion,
    required this.active,
    required this.favorites,
    required this.onBack,
    required this.onMedia,
  });

  final BuyerPromotion? promotion;
  final bool active;
  final BuyerFavorites favorites;
  final VoidCallback onBack;
  final VoidCallback onMedia;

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
              StatusLabel(
                entry.isRefitSample ? refitShowroomSampleLabel : '공급기업 제공',
                accent: true,
              ),
              _FavoriteButton(promotion: entry, favorites: favorites),
              if (entry.hasVideo || entry.publishedRevision != null)
                FilledButton(
                  onPressed: onMedia,
                  child: Text(entry.hasVideo ? '영상 보기' : '기업소개 보기'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          PageHeading(entry.company, entry.serviceSummary),
          if (entry.isRefitSample) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse(entry.sourceUrl!),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: Text(entry.sourceLabel!),
              ),
            ),
            if (entry.companyDashboard case final dashboard?)
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton(
                  onPressed: () => context.go(dashboard.toString()),
                  child: const Text('기업요약 보기'),
                ),
              ),
          ] else if (entry.publishedRevision == null)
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
  const _FavoriteButton({
    required this.promotion,
    required this.favorites,
    this.cardAccent,
  });

  final BuyerPromotion promotion;
  final BuyerFavorites favorites;
  final Color? cardAccent;

  @override
  Widget build(BuildContext context) {
    if (!favorites.available) return const SizedBox.shrink();
    final companyId = promotion.companyId;
    final saved = favorites.contains(companyId);
    final key = ValueKey('showroom-favorite-${promotion.id}');
    final canToggle = favorites.canToggle(companyId);
    Future<void> toggle() async {
      if (await favorites.toggle(companyId) || !context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('찜을 변경하지 못했습니다. 다시 시도하세요.')));
    }

    if (cardAccent case final accent?) {
      return IconButton.outlined(
        key: key,
        tooltip: saved ? '찜한 기업 · 찜 해제' : '찜하기',
        isSelected: saved,
        style: IconButton.styleFrom(
          minimumSize: const Size.square(44),
          visualDensity: VisualDensity.standard,
          tapTargetSize: MaterialTapTargetSize.padded,
          foregroundColor: accent,
          disabledForegroundColor: _note,
          backgroundColor: saved
              ? Color.lerp(Colors.white, accent, 0.12)
              : null,
          side: BorderSide(color: accent.withValues(alpha: 0.58)),
        ),
        onPressed: canToggle ? toggle : null,
        icon: const Icon(Icons.favorite_border, size: 19),
        selectedIcon: const Icon(Icons.favorite, size: 19),
      );
    }

    return OutlinedButton.icon(
      key: key,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        foregroundColor: saved ? _blue : _navy,
        backgroundColor: saved ? const Color(0xFFEAF1FB) : null,
      ),
      onPressed: canToggle ? toggle : null,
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

List<IconData> _operationSymbols(RevenueField field) => switch (field) {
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

class _CaseFigure extends StatelessWidget {
  const _CaseFigure(this.entry);
  final BuyerPromotion entry;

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
                  final symbols = _operationSymbols(entry.field);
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
