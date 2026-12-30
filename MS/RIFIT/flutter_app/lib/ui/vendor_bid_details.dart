part of 'vendor_bids_view.dart';

class VendorBidDetailView extends StatefulWidget {
  const VendorBidDetailView({
    super.key,
    required this.model,
    required this.location,
    required this.kind,
    required this.noticeId,
    this.embedded = false,
    this.fromBidList = false,
    this.onRelated,
    this.onAccessDenied,
  });

  final WorkspaceController model;
  final Uri location;
  final BidKind? kind;
  final String noticeId;
  final bool embedded;
  final bool fromBidList;
  final ValueChanged<String>? onRelated;
  final VoidCallback? onAccessDenied;

  @override
  State<VendorBidDetailView> createState() => _VendorBidDetailViewState();
}

class _VendorBidDetailViewState extends State<VendorBidDetailView> {
  final _detailScroll = ScrollController(keepScrollOffset: false);
  late Future<VendorBidNotice> _notice;
  String? _workingFile;
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    _notice = _read();
  }

  @override
  void dispose() {
    _detailScroll.dispose();
    super.dispose();
  }

  bool _subscriptionDenied(Object error) =>
      widget.kind == BidKind.private &&
      error is WorkspaceException &&
      error.message.contains('유효한 구독');

  Future<VendorBidNotice> _read() async {
    final kind = widget.kind;
    if (kind == null) throw const WorkspaceException('공고 구분을 확인하세요.');
    try {
      return await widget.model.repository.vendorBidDetail(
        kind,
        widget.noticeId,
      );
    } catch (error) {
      if (mounted && _subscriptionDenied(error)) widget.onAccessDenied?.call();
      rethrow;
    }
  }

  Future<void> _download(VendorBidAttachment file) async {
    setState(() => _workingFile = file.id);
    try {
      final saved = await widget.model.repository.vendorBidDownload(
        widget.noticeId,
        file.id,
      );
      if (!mounted) return;
      downloadRfpFile(saved.name, 'application/octet-stream', saved.bytes);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_error(error, '첨부파일을 다운로드하지 못했습니다.'))),
      );
      if (_subscriptionDenied(error)) _notice = _read();
    } finally {
      if (mounted) setState(() => _workingFile = null);
    }
  }

  Future<void> _start(Bid bid) async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      if (await widget.model.openArchive(bid, vendorWorkspace: true) &&
          mounted) {
        context.go('/archive/${Uri.encodeComponent(bid.id)}');
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  bool get _fromAlerts => widget.location.queryParameters['from'] == 'alerts';

  void _goBack() {
    if (widget.fromBidList && context.canPop()) {
      context.pop();
      return;
    }
    context.go(
      _fromAlerts
          ? _alertsPath
          : Uri(
              path: vendorBidsPath,
              queryParameters: {
                ...widget.location.queryParameters,
                if (widget.kind == BidKind.private) 'tab': 'private',
              },
            ).toString(),
    );
  }

  void _related(BidKind kind, String id) {
    if (widget.onRelated case final open?) {
      open(id);
    } else if (widget.fromBidList) {
      context.replace(
        _detailPath(kind, id, widget.location.queryParameters),
        extra: true,
      );
    } else {
      context.go(_detailPath(kind, id, widget.location.queryParameters));
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<VendorBidNotice>(
    future: _notice,
    builder: (context, result) {
      final children = [
        if (!widget.embedded) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.arrow_back, size: 18),
              onPressed: _goBack,
              label: Text(_fromAlerts ? '공고 알림으로' : '공고 목록으로'),
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (result.connectionState != ConnectionState.done)
          const LinearProgressIndicator(semanticsLabel: '공고 상세 확인 중')
        else if (result.data case final notice?)
          if (widget.embedded)
            ..._detail(context, notice)
          else
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _detail(context, notice),
              ),
            )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '공고를 열 수 없습니다',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                _error(
                  result.error ?? StateError('Missing notice'),
                  '공고 정보를 불러오지 못했습니다.',
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _notice = _read()),
                child: const Text('다시 조회'),
              ),
            ],
          ),
      ];
      if (!widget.embedded) return PageSurface(children: children);
      final ready =
          result.connectionState == ConnectionState.done && result.hasData;
      final reduced = MediaQuery.disableAnimationsOf(context);
      return Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        elevation: ready ? 1 : 0,
        shadowColor: const Color(0x220F2949),
        child: TweenAnimationBuilder<double>(
          key: ValueKey(ready),
          tween: Tween(begin: ready && !reduced ? 0 : 1, end: 1),
          duration: reduced ? Duration.zero : const Duration(milliseconds: 180),
          builder: (_, value, child) => Opacity(
            opacity: value,
            alwaysIncludeSemantics: true,
            child: child,
          ),
          child: ListView(
            primary: false,
            controller: _detailScroll,
            padding: const EdgeInsets.all(22),
            children: children,
          ),
        ),
      );
    },
  );

  List<Widget> _detail(BuildContext context, VendorBidNotice notice) {
    final text = Theme.of(context).textTheme;
    final listing = notice.kind == BidKind.public ? '발주기관' : '발주기업';
    final bid = notice.archiveBid;
    final urls = notice.sourceUrl;
    final original = urls != null && urls.scheme == 'https' && urls.hasAuthority
        ? urls
        : null;
    final nuriLookup = notice.source == 'nuri'
        ? Uri.https('www.g2b.go.kr', '/')
        : null;
    final previous = _displayDeadline(notice.previousDeadline);
    final deadline = _displayDeadline(notice.deadline);
    final research = notice.research;
    final review = notice.status == VendorBidStatus.review;
    final deadlineChanged =
        previous != null && deadline != null && previous != deadline;
    final date = deadline == null ? '마감일 확인 필요' : '${_date(deadline)} KST';
    final originals = notice.attachments
        .where((entry) => entry.original)
        .toList();
    final otherAttachments = notice.attachments.where(
      (entry) => !entry.original,
    );
    const registrationLabel = '참가자격 등록 마감';
    final registration = notice.eligibility
        .where((item) => item.startsWith(registrationLabel))
        .firstOrNull;
    final conditions = notice.eligibility
        .where((item) => item != registration)
        .toList();

    Widget section(String heading) => Padding(
      padding: const EdgeInsets.fromLTRB(0, 16, 0, 7),
      child: Semantics(
        header: true,
        child: Text(
          heading,
          style: text.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: _bidNavy,
          ),
        ),
      ),
    );

    return [
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 7,
        runSpacing: 5,
        children: [
          StatusLabel(_kindLabel(notice.kind)),
          if (notice.sourceLabel case final source?) StatusLabel(source),
          if (notice.sample) const StatusLabel('가상 공고 · 체험용'),
          if (notice.corrected)
            const WorkspaceStatus('변경', tone: WorkspaceStatusTone.attention),
          if (notice.reissued) const StatusLabel('재공고'),
          if (widget.model.previewRepository != null)
            _BidBookmark(model: widget.model, notice: notice),
        ],
      ),
      const SizedBox(height: 10),
      Semantics(
        header: true,
        child: Text(
          notice.title,
          style: text.headlineSmall?.copyWith(
            fontSize: widget.embedded ? 22 : 20,
            height: 1.35,
            letterSpacing: -.45,
            fontWeight: FontWeight.w700,
            color: _bidNavy,
          ),
        ),
      ),
      const SizedBox(height: 12),
      _DetailField(listing, notice.agency),
      if (research != null) _DetailField('발주처 유형', research.buyerType),
      section('제출 일정'),
      if (research?.applicationLabel case final label?)
        _DetailField(
          '사전 참여 · $label',
          research?.applicationAt == null
              ? '${research?.applicationDay ?? '확인 필요'} · 시각 미공개'
              : '${_date(research!.applicationAt)} KST',
        ),
      _DetailField(
        review ? '조사 자료상 제출 마감' : research?.finalLabel ?? '입찰 제출 마감',
        date,
      ),
      if (research?.proposalMeetingAt case final meeting?)
        _DetailField('제안설명회', '${_date(meeting)} KST'),
      if (registration != null)
        _DetailField(
          registrationLabel,
          registration
              .substring(registrationLabel.length)
              .replaceFirst(RegExp(r'^\s*[:·]\s*'), '')
              .trim(),
        ),
      const SizedBox(height: 12),
      _DetailField('업무 분야', notice.fieldLabel),
      _DetailField('계약 유형', notice.engagement),
      if (notice.source != null)
        _DetailField(
          '근로자파견 근거',
          notice.engagement == '근로자파견' ? '공고 또는 참가자격에서 확인' : '미확인',
        ),
      if (notice.corrected) ...[
        section('변경 내용'),
        Text(
          deadlineChanged
              ? '제출 마감일시가 ${_date(previous)} KST에서 $date로 변경됐습니다.'
              : notice.changeNotice == '마감일 변경'
              ? '마감일이 변경됐습니다. 최신 확인값은 $date입니다.'
              : '정정 공고입니다. 세부 정정 내용은 확인 필요합니다.',
        ),
      ],
      const Divider(height: 24),
      section('공고 요약'),
      _DetailField('진행 상태', notice.status.label),
      if (review) ...[
        const Text('조사 자료입니다. 발주처 원문과 신규 참여 가능 여부를 확인하세요.'),
        for (final reason in research?.reviewReasons ?? const <String>[])
          _DetailField('확인할 사항', reason),
      ],
      if (notice.number != null)
        _DetailField(
          '공고번호·차수',
          [notice.number, notice.revision].whereType<String>().join(' · '),
        ),
      if (research != null) ...[
        _DetailField('공고 게시일', research.postedOn ?? '확인 필요'),
        _DetailField('출처 유형', research.sourceType ?? '확인 필요'),
        _DetailField('원문 확인일', research.checkedOn ?? '확인 필요'),
        _DetailField('확인 수준', research.verification ?? '확인 필요'),
      ],
      _DetailField(
        '최종 갱신',
        notice.updatedAt == null ? '확인 필요' : '${_date(notice.updatedAt)} KST',
      ),
      section('참가조건'),
      if (conditions.isEmpty)
        const Text('확인된 참가조건이 없습니다.')
      else
        for (final condition in conditions)
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Icon(Icons.remove, size: 13),
                ),
                const SizedBox(width: 7),
                Expanded(child: Text(condition)),
              ],
            ),
          ),
      section('제출 전 확인사항'),
      if (notice.requiredDocuments.isNotEmpty) ...[
        const Text(
          '공고에 명시된 구비서류',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        for (final name in notice.requiredDocuments) Text('• $name'),
        const SizedBox(height: 8),
      ],
      Text(
        notice.sample
            ? '가상 조건입니다. 체험용 공고는 실제 입찰에 사용할 수 없습니다.'
            : '참가 자격, 제출 서류 및 제출 방식은 발주처의 최신 공고 원문에서 확인하세요.',
      ),
      if (notice.originalId != null ||
          notice.supersededBy != null ||
          notice.reissued) ...[
        section('관련 공고'),
        if (notice.originalId case final id?)
          TextButton(
            onPressed: () => _related(notice.kind, id),
            child: const Text('원공고 보기'),
          )
        else if (notice.reissued)
          Text(
            notice.originalNumber == null
                ? '원공고 연결 미확인'
                : '원공고 번호 ${notice.originalNumber!}',
          ),
        if (notice.supersededBy case final id?)
          TextButton(
            onPressed: () => _related(notice.kind, id),
            child: const Text('재공고 보기'),
          ),
      ],
      if (!notice.sample && otherAttachments.isNotEmpty) ...[
        section('공고 첨부'),
        for (final file in otherAttachments) _attachment(file, file.name),
      ],
      if (!notice.sample && original == null && originals.isEmpty) ...[
        const SizedBox(height: 10),
        Text(
          nuriLookup != null
              ? '누리장터에서 공고번호와 차수로 원문을 검색하세요.'
              : '공고 원문을 확인할 수 없습니다.',
        ),
      ],
      const SizedBox(height: 14),
      Wrap(
        spacing: 9,
        runSpacing: 8,
        children: [
          if (!notice.sample && original != null)
            OutlinedButton.icon(
              icon: const Icon(Icons.open_in_new, size: 18),
              onPressed: () => _openBidOriginal(context, original),
              label: Text(review ? '조사 출처 보기' : '원문 공고 보기'),
            ),
          if (!notice.sample && original == null && nuriLookup != null)
            OutlinedButton.icon(
              icon: const Icon(Icons.open_in_new, size: 18),
              onPressed: () => _openBidOriginal(context, nuriLookup),
              label: const Text('누리장터에서 공고 검색'),
            ),
          if (!notice.sample)
            for (final file in originals)
              _attachment(
                file,
                originals.length == 1 ? '원문 공고 보기' : '원문 공고 보기 · ${file.name}',
              ),
          if (bid != null &&
              !widget.model.isPublicPreview &&
              (!notice.sample || widget.model.isDemo))
            FilledButton.icon(
              icon: const Icon(Icons.inventory_2_outlined, size: 18),
              onPressed: _starting || widget.model.busy
                  ? null
                  : () => _start(bid),
              label: Text(_starting ? 'Workspace 여는 중' : 'Workspace에서 준비 시작'),
            ),
        ],
      ),
    ];
  }

  Widget _attachment(VendorBidAttachment file, String label) => TextButton.icon(
    icon: const Icon(Icons.download_outlined, size: 18),
    onPressed: _workingFile == null ? () => _download(file) : null,
    label: Text(_workingFile == file.id ? '파일 확인 중' : label),
  );
}

class _DetailField extends StatelessWidget {
  const _DetailField(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label  ',
            style: const TextStyle(
              color: workspaceMuted,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
          TextSpan(
            text: value,
            style: const TextStyle(
              color: workspaceText,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    ),
  );
}
