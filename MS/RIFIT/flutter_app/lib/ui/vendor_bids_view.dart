import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/demo_repository.dart';
import '../data/models.dart';
import '../data/vendor_bids.dart';
import 'app.dart' show PageHeading, PageSurface, Panel, StatusLabel;
import 'buyer_rfp_browser.dart' show downloadRfpFile;
import 'vendor_sms_control.dart';
import 'workspace_controller.dart';
import 'workspace_design.dart';

part 'vendor_bid_cards.dart';
part 'vendor_bid_details.dart';

const vendorBidsPath = '/work/vendor/bids';
const vendorBidDetailPath = '/bids/:bidKind/:bidId';
const _alertsPath = '/work/vendor/alerts';
const _bidNavy = Color(0xFF17365D);

BidKind? readBidKind(String? value) => switch (value) {
  'public' => BidKind.public,
  'private' => BidKind.private,
  _ => null,
};

String _kindLabel(BidKind kind) => kind == BidKind.public ? '공공기관' : '민간기업';
// Archived notices can carry an open-ended placeholder instead of a deadline.
DateTime? _displayDeadline(DateTime? value) =>
    value == null || value.toUtc().year >= 9999 ? null : value;

String _date(DateTime? date) {
  if (date == null) return '확인 필요';
  final seoul = date.toUtc().add(const Duration(hours: 9));
  String two(int value) => value.toString().padLeft(2, '0');
  return '${seoul.year}.${two(seoul.month)}.${two(seoul.day)} ${two(seoul.hour)}:${two(seoul.minute)}';
}

String _detailPath(BidKind kind, String id, [Map<String, String>? filters]) =>
    Uri(
      path: '/bids/${kind.name}/${Uri.encodeComponent(id)}',
      queryParameters: filters,
    ).toString();

String _error(Object error, String fallback) =>
    error is WorkspaceException ? error.message : fallback;

Future<void> _openBidOriginal(BuildContext context, Uri url) async {
  try {
    if (await launchUrl(url, webOnlyWindowName: '_blank')) return;
  } catch (_) {
    // Browser popup restrictions and URL errors use the same recovery message.
  }
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
      .showSnackBar(const SnackBar(content: Text('공고 원문을 열지 못했습니다.')));
}

class VendorBidsView extends StatefulWidget {
  const VendorBidsView({
    super.key,
    required this.model,
    required this.location,
  });
  final WorkspaceController model;
  final Uri location;

  @override
  State<VendorBidsView> createState() => _VendorBidsViewState();
}

class _VendorBidsViewState extends State<VendorBidsView> {
  late final TextEditingController _text;
  final _listScroll = ScrollController();
  bool _loading = true;
  String? _problem;
  VendorBidPage? _page;
  String? _selectedId;
  bool _detailDenied = false;
  bool _checkingPrivateReturn = false;
  int _request = 0;

  Map<String, String> get _params => widget.location.queryParameters;
  BidKind get _kind => readBidKind(_params['tab']) ?? BidKind.public;
  bool get _publishedPrivate =>
      _kind == BidKind.private && widget.model.isPublicPreview;
  VendorBidQuery get _query => VendorBidQuery(
    search: _params['q'] ?? '',
    field: _params['field'],
    engagement: _params['contract'],
    closed: _params['status'] == 'closed',
    review: _kind == BidKind.private && _params['status'] == 'review',
    allStatuses:
        _publishedPrivate &&
        (_params['status'] == null || _params['status'] == 'all'),
    sort: VendorBidSort.values
        .where((sort) => sort.name == _params['sort'])
        .firstOrNull,
  );

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(text: _query.search);
    _load(notify: false);
  }

  @override
  void didUpdateWidget(covariant VendorBidsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.location.query == widget.location.query) return;
    _text.text = _query.search;
    if (oldWidget.location.queryParameters['tab'] != _params['tab']) {
      _detailDenied = false;
      _selectedId = null;
    }
    if (_listScroll.hasClients) _listScroll.jumpTo(0);
    _page = null;
    _load(notify: false);
  }

  @override
  void dispose() {
    _text.dispose();
    _listScroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool append = false, bool notify = true}) async {
    final request = ++_request;
    void pending() {
      _loading = true;
      _checkingPrivateReturn = false;
      _problem = null;
      // Recheck access before re-rendering private rows.
      if (!append && _kind == BidKind.private) _page = null;
    }

    if (notify) {
      setState(pending);
    } else {
      pending();
    }
    final previous = _page;
    try {
      final page = await widget.model.repository.vendorBidPage(
        _kind,
        _query,
        cursor: append ? previous?.next : null,
      );
      if (!mounted || request != _request) return;
      setState(() {
        _page = append && previous != null && !page.subscriptionRequired
            ? previous.append(page)
            : page;
        if (!_page!.notices.any((notice) => notice.id == _selectedId)) {
          _selectedId = null;
        }
        _loading = false;
      });
    } catch (error) {
      if (!mounted || request != _request) return;
      setState(() {
        if (_kind == BidKind.private) _page = null;
        _problem = _error(error, '공고 목록을 불러오지 못했습니다.');
        _loading = false;
      });
    }
  }

  Future<void> _openDetail(String id) async {
    final kind = _kind;
    final request = _request;
    final detail = context.push<void>(
      _detailPath(kind, id, _params),
      extra: true,
    );
    if (kind == BidKind.private) setState(() => _checkingPrivateReturn = true);
    await detail;
    if (!mounted || kind != BidKind.private || request != _request) return;
    try {
      final allowed = await widget.model.repository.vendorBidPrivateAccess();
      if (!mounted || request != _request) return;
      setState(() {
        _checkingPrivateReturn = false;
        if (!allowed) {
          _page = const VendorBidPage(subscriptionRequired: true);
          _selectedId = null;
        }
      });
    } catch (error) {
      if (!mounted || request != _request) return;
      setState(() {
        _checkingPrivateReturn = false;
        _page = null;
        _selectedId = null;
        _problem = _error(error, '민간 공고 열람 권한을 확인하지 못했습니다.');
      });
    }
  }

  Widget _results(VendorBidPage page) {
    final noResults =
        page.notices.isEmpty &&
        page.next == null &&
        !_loading &&
        _problem == null;
    final empty = noResults
        ? Panel(
            child: Text(
              page.feed?.needsAttention == true
                  ? '이 조건에서 표시할 수 있는 마지막 목록이 없습니다. 동기화 복구 후 다시 확인하세요.'
                  : _kind == BidKind.private &&
                        !_query.closed &&
                        !_query.review &&
                        !_query.allStatuses &&
                        _query.search.isEmpty &&
                        _query.field == null &&
                        _query.engagement == null
                  ? '현재 신규 참여가 가능한 민간 공고가 없습니다.'
                  : '조건에 맞는 공고가 없습니다. 검색어나 필터를 바꿔보세요.',
            ),
          )
        : null;
    final loadMore = page.next == null
        ? null
        : Align(
            alignment: Alignment.center,
            child: OutlinedButton(
              onPressed: _loading ? null : () => _load(append: true),
              child: Text(page.notices.isEmpty ? '다음 공고에서 계속 찾기' : '공고 더 보기'),
            ),
          );
    return LayoutBuilder(
      builder: (context, constraints) {
        final split =
            constraints.maxWidth >= 860 &&
            MediaQuery.textScalerOf(context).scale(16) <= 20;
        final notices = page.notices;
        // Only resolve a default inside the currently authorized result set.
        final selected = split && empty == null && !_detailDenied
            ? notices.where((item) => item.id == _selectedId).firstOrNull ??
                  notices.firstOrNull
            : null;
        Widget card(int index) {
          final notice = notices[index];
          return _NoticeCard(
            key: ValueKey(notice.id),
            notice: notice,
            selected: notice.id == selected?.id,
            bookmark: widget.model.previewRepository == null
                ? null
                : _BidBookmark(model: widget.model, notice: notice),
            open: () {
              if (split) {
                setState(() {
                  _detailDenied = false;
                  _selectedId = notice.id;
                });
              } else {
                _openDetail(notice.id);
              }
            },
          );
        }

        if (!split || empty != null) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ?empty,
              for (var i = 0; i < notices.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                card(i),
              ],
              ?loadMore,
            ],
          );
        }
        return SizedBox(
          height: (MediaQuery.sizeOf(context).height - 145)
              .clamp(440, 760)
              .toDouble(),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 40,
                child: ListView.separated(
                  key: const PageStorageKey('vendor-bid-result-cards'),
                  primary: false,
                  controller: _listScroll,
                  itemCount: notices.length + (loadMore == null ? 0 : 1),
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, index) =>
                      index == notices.length ? loadMore! : card(index),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 60,
                child: selected == null
                    ? const Panel(
                        child: Align(
                          alignment: Alignment.topLeft,
                          child: Text('공고를 선택하면 이곳에서 상세를 볼 수 있습니다.'),
                        ),
                      )
                    : VendorBidDetailView(
                        key: ValueKey((
                          _kind,
                          selected.id,
                          selected.deadline,
                          selected.revision,
                        )),
                        model: widget.model,
                        location: widget.location,
                        kind: _kind,
                        noticeId: selected.id,
                        embedded: true,
                        onRelated: (id) {
                          if (notices.any((notice) => notice.id == id)) {
                            setState(() => _selectedId = id);
                          } else {
                            _openDetail(id);
                          }
                        },
                        onAccessDenied: _kind == BidKind.private
                            ? () {
                                _detailDenied = true;
                                _load();
                              }
                            : null,
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _change(Map<String, String?> values) {
    final next = Map<String, String>.of(_params);
    values.forEach((key, value) {
      if (value == null || value.isEmpty) {
        next.remove(key);
      } else {
        next[key] = value;
      }
    });
    final uri = Uri(
      path: vendorBidsPath,
      queryParameters: next.isEmpty ? null : next,
    );
    if (uri.query == widget.location.query) {
      _load();
    } else {
      context.replace(uri.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    final demo = widget.model.repository;
    final scope = widget.model.isPublicPreview
        ? null
        : widget.model.vendorSmsScope;
    const heading = _BidHeading(
      '입찰 공고',
      '업무에 맞는 입찰 공고를 찾고 제출 일정과 참가조건을 확인하세요.',
    );
    return PageSurface(
      children: [
        if (scope == null)
          heading
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final control = VendorSmsControl(
                key: ValueKey(scope),
                model: widget.model,
                scope: scope,
                samplePrivateAccess: demo is DemoRepository
                    ? demo.vendorBidDemoSubscription
                    : null,
              );
              if (constraints.maxWidth < 680 ||
                  MediaQuery.textScalerOf(context).scale(16) > 21) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [heading, control, const SizedBox(height: 14)],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Expanded(child: heading),
                  const SizedBox(width: 24),
                  SizedBox(width: 340, child: control),
                ],
              );
            },
          ),
        _SourceTabs(
          kind: _kind,
          showSubscriptionBadge:
              !widget.model.isPublicPreview &&
              widget.model.subscriptionLimitsApplied,
          onChange: (kind) {
            if (kind != _kind) {
              _change({
                'tab': kind == BidKind.public ? null : kind.name,
                'q': null,
                'field': null,
                'contract': null,
                'status': null,
                'sort': null,
              });
            }
          },
        ),
        const SizedBox(height: 10),
        if (_kind == BidKind.private &&
            demo is DemoRepository &&
            !widget.model.isPublicPreview) ...[
          _NoticeStrip(
            icon: Icons.science_outlined,
            title: '민간 공고 · 체험용',
            description: '가상 데이터로 일반회원과 구독회원 화면을 전환해 볼 수 있습니다.',
            action: OutlinedButton(
              onPressed: _loading
                  ? null
                  : () {
                      demo.vendorBidDemoSubscription =
                          !demo.vendorBidDemoSubscription;
                      _load();
                    },
              child: Text(
                demo.vendorBidDemoSubscription ? '일반회원으로 보기' : '구독회원으로 체험',
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (page?.subscriptionRequired == true) ...[
          if (widget.model.subscriptionLimitsApplied)
            const _SubscriptionNotice()
          else
            const Text('이 회사 공간에서 민간 공고에 접근할 수 없습니다.'),
        ] else ...[
          if (_kind == BidKind.private &&
              !widget.model.isPublicPreview &&
              page != null) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => context.go(_alertsPath),
                icon: const Icon(Icons.notifications_none),
                label: const Text('관심 분야 알림 설정'),
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (page?.feed case final feed?) ...[
            _FeedNotice(
              kind: _kind,
              status: feed,
              publicSnapshot: widget.model.isPublicPreview,
              lastSuccessAt: page?.lastSuccessAt,
              newCount: page?.newCount,
              retry: feed.needsAttention && !_loading ? _load : null,
            ),
            const SizedBox(height: 10),
          ],
          if (_kind == BidKind.public || !_loading || page != null)
            _Filters(
              controller: _text,
              query: _query,
              kind: _kind,
              showAllStatuses: _publishedPrivate,
              onSearch: () => _change({'q': _text.text.trim()}),
              onField: (field) =>
                  _change({'field': field, 'q': _text.text.trim()}),
              onContract: (contract) =>
                  _change({'contract': contract, 'q': _text.text.trim()}),
              onStatus: (status) =>
                  _change({'status': status, 'q': _text.text.trim()}),
              onSort: (sort) =>
                  _change({'sort': sort?.name, 'q': _text.text.trim()}),
              onReset: () {
                _text.clear();
                _change({
                  'q': null,
                  'field': null,
                  'contract': null,
                  'status': null,
                  'sort': null,
                });
              },
            ),
          if (_loading) ...[
            const SizedBox(height: 10),
            const LinearProgressIndicator(semanticsLabel: '공고 불러오는 중'),
          ],
          if (_problem case final problem?) ...[
            const SizedBox(height: 12),
            _NoticeStrip(
              icon: Icons.error_outline,
              title: '목록 조회 실패',
              description: problem,
              action: OutlinedButton(
                onPressed: _load,
                child: const Text('다시 조회'),
              ),
            ),
          ],
          if (page != null) ...[
            if (_kind == BidKind.private &&
                !_query.closed &&
                !_query.review) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: () => _change({'status': 'closed'}),
                    child: const Text('지난 공고 보기'),
                  ),
                  OutlinedButton(
                    onPressed: () => _change({'status': 'review'}),
                    child: const Text('확인 필요 자료 보기'),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            if (page.feed?.needsAttention != true || page.notices.isNotEmpty)
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      header: true,
                      child: Text(
                        page.total != null
                            ? '공고 ${page.total}건'
                            : page.next == null
                            ? '공고 ${page.notices.length}건'
                            : '표시 중인 공고 ${page.notices.length}건',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ),
                  Text(
                    '마감일시 · 한국시간',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            const SizedBox(height: 8),
            if (_checkingPrivateReturn)
              const LinearProgressIndicator(semanticsLabel: '민간 공고 열람 권한 확인 중'),
            Visibility(
              visible: !_checkingPrivateReturn,
              maintainState: true,
              maintainAnimation: true,
              maintainSize: true,
              child: _results(page),
            ),
          ],
        ],
      ],
    );
  }
}

class _BidBookmark extends StatelessWidget {
  const _BidBookmark({required this.model, required this.notice});
  final WorkspaceController model;
  final VendorBidNotice notice;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final saved = model.workspace.saved.contains(notice.id);
      return TextButton.icon(
        key: ValueKey('bookmark-${notice.id}'),
        style: TextButton.styleFrom(
          backgroundColor: saved ? workspaceSelection : null,
          foregroundColor: saved ? workspaceBlue : _bidNavy,
        ),
        icon: Icon(saved ? Icons.bookmark : Icons.bookmark_border, size: 18),
        label: Text(saved ? '찜 해제' : '찜하기'),
        onPressed: model.busy
            ? null
            : () async {
                if (!await model.toggleNotice(notice) && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(model.error ?? '찜 상태를 저장하지 못했습니다.')),
                  );
                }
              },
      );
    },
  );
}

class _BidHeading extends StatelessWidget {
  const _BidHeading(this.title, this.subtitle);
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.copyWith(
          headlineMedium: theme.textTheme.headlineMedium?.copyWith(
            color: _bidNavy,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      child: PageHeading(title, subtitle),
    );
  }
}

class _SourceTabs extends StatelessWidget {
  const _SourceTabs({
    required this.kind,
    required this.onChange,
    required this.showSubscriptionBadge,
  });
  final BidKind kind;
  final ValueChanged<BidKind> onChange;
  final bool showSubscriptionBadge;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          for (final option in BidKind.values)
            Expanded(
              child: Semantics(
                selected: option == kind,
                child: Container(
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: option == kind
                            ? colors.primary
                            : Colors.transparent,
                        width: 3,
                      ),
                    ),
                  ),
                  child: TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 54),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 10,
                      ),
                      foregroundColor: option == kind
                          ? colors.primary
                          : colors.onSurface,
                    ),
                    onPressed: () => onChange(option),
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          _kindLabel(option),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        if (option == BidKind.private && showSubscriptionBadge)
                          const StatusLabel('구독 전용'),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _NoticeStrip extends StatelessWidget {
  const _NoticeStrip({
    required this.icon,
    required this.title,
    required this.description,
    this.action,
  });
  final IconData icon;
  final String title;
  final String description;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, color: colors.primary, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
                if (action case final button?) ...[
                  const SizedBox(height: 8),
                  button,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FeedNotice extends StatelessWidget {
  const _FeedNotice({
    required this.kind,
    required this.status,
    this.publicSnapshot = false,
    required this.lastSuccessAt,
    required this.newCount,
    required this.retry,
  });
  final BidKind kind;
  final PublicBidFeedStatus status;
  final bool publicSnapshot;
  final DateTime? lastSuccessAt;
  final int? newCount;
  final VoidCallback? retry;
  @override
  Widget build(BuildContext context) {
    final time = lastSuccessAt == null
        ? '성공한 동기화 기록이 없습니다.'
        : '마지막 동기화 ${_date(lastSuccessAt)} KST';
    final isPublic = kind == BidKind.public;
    final name = isPublic ? '나라장터' : '누리장터';
    final latest = newCount == null
        ? time
        : '${newCount == 0 ? '신규 공고 없음' : '신규 공고 $newCount건'} · $time';
    return switch (status) {
      PublicBidFeedStatus.ready => Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.schedule_rounded,
                size: 16,
                color: workspaceMuted,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  isPublic
                      ? (publicSnapshot ? '나라장터 공개 공고 · 보관본' : '나라장터 용역 공고')
                      : '누리장터 민간 용역 공고',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          Text(
            publicSnapshot && lastSuccessAt != null
                ? '수집 기준 ${_date(lastSuccessAt)} KST'
                : latest,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
      PublicBidFeedStatus.unconfigured => _NoticeStrip(
        icon: Icons.info_outline,
        title: isPublic && lastSuccessAt == null
            ? '나라장터 미연동 · 체험용'
            : '$name 수집 미연동',
        description: lastSuccessAt != null
            ? '마지막으로 확인한 목록을 표시합니다. $time'
            : isPublic
            ? '아래 목록은 가상 공고입니다.'
            : '리핏에 등록된 민간 공고를 표시합니다.',
      ),
      PublicBidFeedStatus.stale || PublicBidFeedStatus.failed => _NoticeStrip(
        icon: Icons.sync_problem,
        title: status == PublicBidFeedStatus.failed
            ? '$name 공고 수집 실패'
            : '$name 공고 수집 지연',
        description: lastSuccessAt == null
            ? time
            : '마지막으로 확인한 목록을 표시합니다. $time',
        action: OutlinedButton(onPressed: retry, child: const Text('다시 조회')),
      ),
    };
  }
}

class _SubscriptionNotice extends StatelessWidget {
  const _SubscriptionNotice();
  @override
  Widget build(BuildContext context) => const _NoticeStrip(
    icon: Icons.lock_outline,
    title: '민간기업 공고는 구독 전용입니다.',
    description:
        '구독회원은 리핏에 공개 승인을 받은 민간 공고를 열람하고, 관심 분야의 새 공고를 앱에서 알림으로 받을 수 있습니다.',
  );
}

class _Filters extends StatelessWidget {
  const _Filters({
    required this.controller,
    required this.query,
    required this.kind,
    required this.showAllStatuses,
    required this.onSearch,
    required this.onReset,
    required this.onField,
    required this.onContract,
    required this.onStatus,
    required this.onSort,
  });
  final TextEditingController controller;
  final VendorBidQuery query;
  final BidKind kind;
  final bool showAllStatuses;
  final VoidCallback onSearch;
  final VoidCallback onReset;
  final ValueChanged<String?> onField;
  final ValueChanged<String?> onContract;
  final ValueChanged<String?> onStatus;
  final ValueChanged<VendorBidSort?> onSort;

  @override
  Widget build(BuildContext context) => Panel(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final slots = width >= 740
            ? 4
            : width >= 270 && MediaQuery.textScalerOf(context).scale(16) <= 20
            ? 2
            : 1;
        final itemWidth = (width - (slots - 1) * 12) / slots;
        final pastLabel = kind == BidKind.private ? '지난 공고' : '마감·취소';
        final input = TextField(
          controller: controller,
          maxLength: 100,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => onSearch(),
          decoration: InputDecoration(
            labelText: '공고명·발주처·공고번호 검색',
            isDense: true,
            prefixIcon: const Icon(Icons.search_rounded, size: 21),
            filled: true,
            fillColor: const Color(0xFFF7F9FC),
            enabledBorder: OutlineInputBorder(
              borderSide: const BorderSide(color: workspaceLine),
              borderRadius: BorderRadius.circular(10),
            ),
            focusedBorder: OutlineInputBorder(
              borderSide: const BorderSide(color: workspaceBlue, width: 1.5),
              borderRadius: BorderRadius.circular(10),
            ),
            counterText: '',
          ),
        );
        final actions = Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: [
            TextButton(onPressed: onReset, child: const Text('초기화')),
            FilledButton(onPressed: onSearch, child: const Text('검색')),
          ],
        );
        final inline =
            width >= 550 && MediaQuery.textScalerOf(context).scale(16) < 21;
        final status = query.allStatuses
            ? '전체 상태'
            : query.review
            ? '확인 필요'
            : query.closed
            ? pastLabel
            : '진행 중';
        final selects = Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SizedBox(
              width: itemWidth,
              child: _FilterSelect(
                label: '업무 분야',
                current: query.field,
                options: const [...vendorBidFields, '확인 필요'],
                removeOptionSpaces: true,
                change: onField,
              ),
            ),
            SizedBox(
              width: itemWidth,
              child: _FilterSelect(
                label: '계약 유형',
                current: query.engagement,
                options: vendorContractTypes,
                change: onContract,
              ),
            ),
            SizedBox(
              width: itemWidth,
              child: _FilterSelect(
                label: '진행 상태',
                current: status,
                options: [
                  if (showAllStatuses) '전체 상태',
                  '진행 중',
                  pastLabel,
                  if (kind == BidKind.private) '확인 필요',
                ],
                includeAll: false,
                change: (value) => onStatus(switch (value) {
                  '확인 필요' => 'review',
                  '진행 중' when showAllStatuses => 'active',
                  _ when value == pastLabel => 'closed',
                  _ => null,
                }),
              ),
            ),
            SizedBox(
              width: itemWidth,
              child: _FilterSelect(
                label: '정렬',
                current: query.sort?.label ?? '기본 마감순',
                options: [
                  '기본 마감순',
                  ...VendorBidSort.values.map((sort) => sort.label),
                ],
                includeAll: false,
                change: (value) => onSort(
                  VendorBidSort.values
                      .where((sort) => sort.label == value)
                      .firstOrNull,
                ),
              ),
            ),
          ],
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (inline)
              Row(
                children: [
                  Expanded(child: input),
                  const SizedBox(width: 12),
                  actions,
                ],
              )
            else
              input,
            if (inline) ...[
              const SizedBox(height: 10),
              selects,
            ] else ...[
              ExpansionTile(
                key: PageStorageKey(('bid-search-options', kind)),
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 12),
                title: const Text(
                  '필터 및 정렬',
                  style: TextStyle(
                    fontSize: 14,
                    color: _bidNavy,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  [
                    if (query.field != null) query.field!.replaceAll(' ', ''),
                    if (query.engagement != null) query.engagement!,
                    status,
                    query.sort?.label ?? '기본 마감순',
                  ].join(' · '),
                  style: const TextStyle(fontSize: 13, height: 1.45),
                ),
                children: [selects],
              ),
            ],
            if (!inline) ...[const SizedBox(height: 8), actions],
          ],
        );
      },
    ),
  );
}

class _FilterSelect extends StatelessWidget {
  const _FilterSelect({
    required this.label,
    required this.current,
    required this.options,
    required this.change,
    this.includeAll = true,
    this.removeOptionSpaces = false,
  });
  final String label;
  final String? current;
  final List<String> options;
  final ValueChanged<String?> change;
  final bool includeAll;
  final bool removeOptionSpaces;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    key: ValueKey((label, current)),
    initialValue: options.contains(current) ? current : '',
    isExpanded: true,
    style: Theme.of(context).textTheme.bodyMedium
        ?.copyWith(fontWeight: FontWeight.w600),
    decoration: InputDecoration(
      labelText: label,
      isDense: true,
      contentPadding: const EdgeInsets.fromLTRB(6, 10, 3, 8),
    ),
    items: [
      if (includeAll) const DropdownMenuItem(value: '', child: Text('전체')),
      ...options.map((option) {
        final optionLabel = removeOptionSpaces
            ? option.replaceAll(' ', '')
            : option;
        return DropdownMenuItem(
          value: option,
          child: Semantics(
            label: optionLabel,
            excludeSemantics: true,
            child: Text(optionLabel),
          ),
        );
      }),
    ],
    onChanged: (value) => change(value == '' ? null : value),
  );
}

class VendorPrivateAlerts extends StatefulWidget {
  const VendorPrivateAlerts({super.key, required this.model});
  final WorkspaceController model;
  @override
  State<VendorPrivateAlerts> createState() => _VendorPrivateAlertsState();
}

class _VendorPrivateAlertsState extends State<VendorPrivateAlerts> {
  late Future<VendorBidAlertsData> _alerts;
  final _fields = <String>{};
  bool _saving = false;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _alerts = _read();
  }

  Future<VendorBidAlertsData> _read() async {
    final data = await widget.model.repository.vendorBidAlerts();
    if (mounted) {
      _fields
        ..clear()
        ..addAll(data.fields);
      _changed = false;
    }
    return data;
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.model.repository.saveVendorBidInterests(_fields.toList());
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_error(error, '관심 분야를 저장하지 못했습니다.'))),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _alerts = _read();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<VendorBidAlertsData>(
    future: _alerts,
    builder: (context, result) {
      if (result.connectionState != ConnectionState.done) {
        return const LinearProgressIndicator(semanticsLabel: '민간 공고 알림 확인 중');
      }
      final data = result.data;
      if (data == null) {
        return _NoticeStrip(
          icon: Icons.error_outline,
          title: '민간 공고 알림 조회 실패',
          description: _error(
            result.error ?? StateError('Missing alerts'),
            '잠시 후 다시 조회하세요.',
          ),
          action: OutlinedButton(
            onPressed: () => setState(() => _alerts = _read()),
            child: const Text('다시 조회'),
          ),
        );
      }
      if (data.subscriptionRequired) {
        return widget.model.subscriptionLimitsApplied
            ? const _SubscriptionNotice()
            : const Text('이 회사 공간에서 민간 공고 알림에 접근할 수 없습니다.');
      }
      return Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('민간 공고 관심 분야', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              widget.model.isDemo
                  ? '체험용입니다. 관심 분야를 저장하면 해당 분야의 샘플 알림이 표시됩니다.'
                  : '관심 분야 저장 후 공개되는 새 공고를 이 화면에서 확인할 수 있습니다.',
            ),
            const SizedBox(height: 9),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final field in vendorBidFields)
                  FilterChip(
                    label: Text(field),
                    selected: _fields.contains(field),
                    onSelected: _saving
                        ? null
                        : (selected) => setState(() {
                            if (selected) {
                              _fields.add(field);
                            } else {
                              _fields.remove(field);
                            }
                            _changed =
                                _fields.length != data.fields.length ||
                                !_fields.containsAll(data.fields);
                          }),
                  ),
              ],
            ),
            const SizedBox(height: 9),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilledButton(
                  onPressed: _changed && !_saving ? _save : null,
                  child: Text(_saving ? '저장 중' : '관심 분야 저장'),
                ),
                OutlinedButton(
                  onPressed: _saving
                      ? null
                      : () => setState(() => _alerts = _read()),
                  child: const Text('알림 새로고침'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(),
            Text('최근 민간 공고 알림', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            if (data.notices.isEmpty) const Text('새로 도착한 관심 분야 공고가 없습니다.'),
            for (final notice in data.notices)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.notifications_none),
                title: Text(notice.title),
                subtitle: Text(notice.field + (notice.sample ? ' · 샘플' : '')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go(
                  _detailPath(notice.kind, notice.id, const {'from': 'alerts'}),
                ),
              ),
          ],
        ),
      );
    },
  );
}
