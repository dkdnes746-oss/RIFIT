import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../company_summary/buyer_company_catalog.dart' show RevenueField;
import '../company_summary/buyer_comparison.dart' show hyosungItxProfileId;
import '../company_summary/contact_center_opinion.dart'
    show hyosungItxLegalName, contactCenterOpinionSources;
import '../data/buyer_showroom.dart';
import 'app.dart' show PageSurface, StatusLabel;
import 'buyer_showroom_view.dart' show BuyerPromotionCard, showIntroduction;
import 'showroom_video_stub.dart'
    if (dart.library.js_interop) 'showroom_video_web.dart';
import 'vendor_company_deck_view.dart' show vendorCompanyDeckLabel;

const _deckBackground = Color(0xFFF5F7FA);
const _deckLine = Color(0xFFDCE3E9);
const _deckPreview = Color(0xFFEDF7F6);
const _deckGreen = Color(0xFF176B68);
const _deckInk = Color(0xFF202B36);
const _deckVideoColor = Color(0xFF202931);

// These offsets match the bundled MP4 and Korean caption cues.
const _sampleChapterStarts = [0, 3000, 6000, 9000, 12000];
const _sampleRuntimeLabel = '15초';
const _sampleLabel = '리핏 제작 · 공개자료 기반 예시';
const _sampleServiceUrl =
    'https://www.hyosungitx.com/ko/business/contactCenterService.do';

BuyerPromotion _samplePromotion(String summary) {
  final folder = Uri.base.resolve('company-deck-example/');
  return BuyerPromotion(
    id: 'deck-public-example',
    companyId: hyosungItxProfileId,
    company: hyosungItxLegalName,
    field: RevenueField.contactCenter,
    serviceSummary: summary,
    caseTitle: '',
    tasks: const [],
    scale: '',
    duration: '',
    services: const [],
    startsAt: DateTime.utc(1970),
    expiresAt: DateTime.utc(9999),
    videoUrl: folder.resolve('intro.mp4?v=inline-promo-15s').toString(),
    captionsUrl: folder.resolve('captions.vtt?v=inline-promo-15s').toString(),
    posterUrl: folder.resolve('poster.jpg?v=inline-promo-15s').toString(),
    sourceLabel: '효성ITX 공식 서비스 소개',
    sourceUrl: _sampleServiceUrl,
  );
}

const _chapterTitles = [
  "기업 개요",
  "컨택센터 운영·구축",
  "컨택센터 운영 컨설팅",
  "IPCC·클라우드 기반 AICC 인프라",
  "서비스 종합 소개",
];
const _sampleSummary = "기업의 고객 상담 업무와 이를 뒷받침하는 센터 구축·운영 지원을 함께 제공합니다.";

/// Read-only preview for the public supplier workspace.
class VendorCompanyDeckPreview extends StatefulWidget {
  const VendorCompanyDeckPreview({super.key, required this.onSignIn});

  final VoidCallback onSignIn;

  @override
  State<VendorCompanyDeckPreview> createState() =>
      _VendorCompanyDeckPreviewState();
}

class _VendorCompanyDeckPreviewState extends State<VendorCompanyDeckPreview> {
  int _stage = 2;
  int _chapter = 0;
  ({Duration position, int revision})? _sampleSeek;

  void _selectChapter(int index) => setState(() {
    _chapter = index;
    _sampleSeek = (
      position: Duration(milliseconds: _sampleChapterStarts[index]),
      revision: (_sampleSeek?.revision ?? 0) + 1,
    );
    if (_stage == 4) _stage = 2;
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sample = _samplePromotion(_sampleSummary);
    return Theme(
      data: theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(
          primary: _deckGreen,
          onPrimary: Colors.white,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: _deckGreen,
            foregroundColor: Colors.white,
            elevation: 0,
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(foregroundColor: _deckGreen),
        ),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: _deckInk, fontSize: 14.5),
        child: ColoredBox(
          color: _deckBackground,
          child: PageSurface(
            scrollId: 'company-deck-public-preview',
            children: [
              Semantics(
                header: true,
                child: const Text(
                  vendorCompanyDeckLabel,
                  style: TextStyle(
                    color: _deckInk,
                    fontSize: 27,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _stageStrip(),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: StatusLabel(_sampleLabel),
                    ),
                  ),
                  FilledButton(
                    onPressed: widget.onSignIn,
                    child: const Text('로그인'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _workLayout(
                _outline(),
                _stage == 4
                    ? _publicShowcase(context, sample)
                    : _publicVideo(sample),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stageStrip() => LayoutBuilder(
    builder: (context, box) {
      const titles = ['기업 정보 입력', 'AI 회사소개서 제작', 'AI 홍보영상 제작', 'Showcase 게시'];
      final wide = box.maxWidth >= 770;
      final width = (box.maxWidth - (wide ? 24 : 8)) / (wide ? 4 : 2);
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (index, title) in titles.indexed)
            SizedBox(
              width: width,
              child: _DeckOutlineItem(
                number: index + 1,
                title: title,
                selected: index + 1 == _stage,
                onTap: index == 0 || index + 1 == _stage
                    ? null
                    : () => setState(() => _stage = index + 1),
              ),
            ),
        ],
      );
    },
  );

  Widget _outline() => _DeckSurface(
    padding: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _DeckHeading('슬라이드 목차'),
        const SizedBox(height: 9),
        for (final (index, title) in _chapterTitles.indexed) ...[
          _DeckOutlineItem(
            key: ValueKey('company-deck-slide-$index'),
            number: index + 1,
            title: title,
            selected: _chapter == index,
            onTap: () => _selectChapter(index),
          ),
          if (index + 1 < _chapterTitles.length) const SizedBox(height: 4),
        ],
      ],
    ),
  );

  Widget _sampleLinks() => Wrap(
    spacing: 8,
    children: [
      TextButton(
        onPressed: () => launchUrl(Uri.parse(_sampleServiceUrl)),
        child: const Text('효성ITX 서비스 원문'),
      ),
      TextButton(
        onPressed: () => launchUrl(
          Uri.parse(
            contactCenterOpinionSources
                .firstWhere((source) => source.id == hyosungItxProfileId)
                .filingUrl,
          ),
        ),
        child: const Text('DART 사업보고서'),
      ),
    ],
  );

  Widget _publicVideo(BuyerPromotion sample) => _DeckSurface(
    color: _deckPreview,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _DeckHeading('AI 기업 홍보영상'),
        const SizedBox(height: 8),
        const Text('슬라이드 기반 샘플 · $_sampleRuntimeLabel · 한국어 자막'),
        const SizedBox(height: 12),
        AspectRatio(
          key: const ValueKey('company-deck-video-preview'),
          aspectRatio: 16 / 9,
          child: ColoredBox(
            color: _deckVideoColor,
            child: showroomVideo(
              url: sample.videoUrl,
              captionsUrl: sample.captionsUrl,
              posterUrl: sample.posterUrl,
              seekRequest: _sampleSeek,
              inlinePreview: true,
            ),
          ),
        ),
        _sampleLinks(),
      ],
    ),
  );

  Widget _publicShowcase(BuildContext context, BuyerPromotion sample) =>
      _DeckSurface(
        color: _deckPreview,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _DeckHeading('Showcase 카드 예시'),
            const SizedBox(height: 8),
            const Text('$_sampleLabel · $_sampleRuntimeLabel 영상'),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 525),
                child: BuyerPromotionCard(
                  promotion: sample,
                  onMedia: () => showIntroduction(context, sample),
                ),
              ),
            ),
            _sampleLinks(),
          ],
        ),
      );

  Widget _workLayout(Widget outline, Widget content) => LayoutBuilder(
    builder: (context, box) {
      if (box.maxWidth < 760 ||
          MediaQuery.textScalerOf(context).scale(16) > 21) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [outline, const SizedBox(height: 12), content],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 25, child: outline),
          const SizedBox(width: 16),
          Expanded(flex: 75, child: content),
        ],
      );
    },
  );
}

class _DeckSurface extends StatelessWidget {
  const _DeckSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color = Colors.white,
  });

  final Widget child;
  final EdgeInsets padding;
  final Color color;

  @override
  Widget build(BuildContext context) => Material(
    color: color,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(10)),
      side: BorderSide(color: _deckLine),
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: padding, child: child),
  );
}

class _DeckHeading extends StatelessWidget {
  const _DeckHeading(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      title,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: _deckInk,
      ),
    ),
  );
}

class _DeckOutlineItem extends StatelessWidget {
  const _DeckOutlineItem({
    super.key,
    required this.number,
    required this.title,
    required this.selected,
    this.onTap,
  });

  final int number;
  final String title;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ink = selected ? _deckGreen : _deckInk;
    final label = number.toString().padLeft(2, '0');
    return Semantics(
      selected: selected,
      button: onTap != null,
      child: Material(
        color: selected ? _deckPreview : Colors.white,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
              child: Row(
                children: [
                  Text(label, style: TextStyle(color: ink, fontSize: 13)),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        color: ink,
                        fontSize: 14,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
