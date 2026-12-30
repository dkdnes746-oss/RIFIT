part of 'vendor_bids_view.dart';

class _NoticeCard extends StatefulWidget {
  const _NoticeCard({
    super.key,
    required this.notice,
    required this.selected,
    required this.open,
    this.bookmark,
  });

  final VendorBidNotice notice;
  final bool selected;
  final VoidCallback open;
  final Widget? bookmark;

  @override
  State<_NoticeCard> createState() => _NoticeCardState();
}

class _NoticeCardState extends State<_NoticeCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final notice = widget.notice;
    final colors = Theme.of(context).colorScheme;
    final research = notice.research;
    final original = notice.sourceUrl;
    final classification = [
      notice.fieldLabel,
      if (notice.engagement == '근로자파견') notice.engagement,
      ?notice.sourceLabel,
    ].join(' · ');
    final title = Text(
      notice.title,
      maxLines: MediaQuery.sizeOf(context).width < 540 ? 3 : 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontFamily: 'Pretendard',
        fontSize: 16,
        height: 1.28,
        fontWeight: FontWeight.w700,
        color: _bidNavy,
      ),
    );
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          notice.agency,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 13,
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          classification,
          style: const TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 13,
            color: _bidNavy,
          ),
        ),
        if (research != null)
          Text(
            [research.buyerType, notice.status.label].join(' · '),
            style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
          ),
        if (notice.corrected) ...[
          const SizedBox(height: 7),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              const WorkspaceStatus('변경', tone: WorkspaceStatusTone.attention),
            ],
          ),
        ],
      ],
    );
    final deadline = _CardDeadline(notice);
    final listedDeadline = _displayDeadline(
      research?.nextDeadline ?? notice.deadline,
    );
    final a11y = [
      notice.title,
      notice.agency,
      classification,
      if (research != null) research.buyerType,
      if (notice.corrected) '변경',
      if (listedDeadline == null)
        '마감일 확인 필요'
      else
        '${research?.nextDeadline != null ? '다음 마감' : '제출 마감'} ${_date(listedDeadline)} 한국시간',
      notice.status.label,
    ].join(', ');

    final card = Semantics(
      button: true,
      selected: widget.selected,
      focusable: true,
      focused: _focused,
      label: a11y,
      onTap: widget.open,
      excludeSemantics: true,
      child: Material(
        clipBehavior: Clip.antiAlias,
        shape: _focused
            ? const RoundedRectangleBorder(
                side: BorderSide(color: workspaceBlue, width: 2),
              )
            : null,
        color: widget.selected ? const Color(0xFFF0EEFC) : colors.surface,
        child: Stack(
          children: [
            if (widget.selected)
              const Positioned(
                left: 0,
                top: 16,
                bottom: 2,
                width: 3,
                child: ColoredBox(color: Color(0xFF7056BE)),
              ),
            InkWell(
              onTap: widget.open,
              onFocusChange: (focused) => setState(() => _focused = focused),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  15,
                  14,
                  widget.bookmark == null ? 15 : 3,
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth < 290 ||
                        MediaQuery.textScalerOf(context).scale(16) > 20) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          title,
                          const SizedBox(height: 8),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: body),
                              const SizedBox(width: 12),
                              Expanded(child: deadline),
                            ],
                          ),
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [title, const SizedBox(height: 6), body],
                          ),
                        ),
                        const SizedBox(width: 12),
                        SizedBox(width: 106, child: deadline),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final showOriginal =
        research != null &&
        original != null &&
        original.scheme == 'https' &&
        original.hasAuthority;
    if (!showOriginal && widget.bookmark == null) return card;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        card,
        Material(
          color: widget.selected ? const Color(0xFFF0EEFC) : colors.surface,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 10, bottom: 4),
              child: Wrap(
                spacing: 6,
                children: [
                  ?widget.bookmark,
                  if (widget.selected)
                    const Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 4,
                      ),
                      child: Text(
                        '선택됨',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF574299),
                        ),
                      ),
                    ),
                  if (showOriginal)
                    TextButton.icon(
                      icon: const Icon(Icons.open_in_new, size: 15),
                      onPressed: () => _openBidOriginal(context, original),
                      label: Text(
                        notice.status == VendorBidStatus.review
                            ? '조사 출처 보기'
                            : '원문 보기',
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CardDeadline extends StatelessWidget {
  const _CardDeadline(this.notice);
  final VendorBidNotice notice;

  @override
  Widget build(BuildContext context) {
    final nextDeadline = notice.research?.nextDeadline;
    final closes = _displayDeadline(nextDeadline ?? notice.deadline);
    final colors = Theme.of(context).colorScheme;
    final label = TextStyle(
      fontFamily: 'Pretendard',
      fontSize: 13,
      color: colors.onSurfaceVariant,
      height: 1.3,
    );
    if (notice.status == VendorBidStatus.review) {
      return Text('일정 확인 필요', textAlign: TextAlign.end, style: label);
    }
    if (closes == null) {
      return Text('마감일 확인 필요', textAlign: TextAlign.end, style: label);
    }

    final clock = DateTime.now();
    DateTime kstDate(DateTime value) {
      final seoul = value.toUtc().add(const Duration(hours: 9));
      return DateTime.utc(seoul.year, seoul.month, seoul.day);
    }

    final days = kstDate(closes).difference(kstDate(clock)).inDays;
    final open = notice.status.active && closes.isAfter(clock);
    final urgent = open && days <= 2;
    final date = _date(closes).split(' ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (nextDeadline != null)
          Text('다음 마감', textAlign: TextAlign.end, style: label),
        Text(
          date.first,
          textAlign: TextAlign.end,
          style: label.copyWith(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        Text(date.last, textAlign: TextAlign.end, style: label),
        const SizedBox(height: 6),
        Text(
          open
              ? (days == 0 ? '오늘 마감' : 'D-$days')
              : notice.status == VendorBidStatus.registrationClosed
              ? notice.status.label
              : notice.status == VendorBidStatus.cancelled
              ? '취소'
              : '마감',
          textAlign: TextAlign.end,
          style: label.copyWith(
            fontWeight: FontWeight.w700,
            color: urgent ? const Color(0xFF8A4709) : colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
