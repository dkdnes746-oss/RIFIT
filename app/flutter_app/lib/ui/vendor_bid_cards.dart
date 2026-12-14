part of 'vendor_bids_view.dart';

class _BidFavoriteButton extends StatelessWidget {
  const _BidFavoriteButton({
    required this.model,
    required this.notice,
    this.showLabel = false,
  });

  final WorkspaceController model;
  final VendorBidNotice notice;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final saved = model.isVendorBidFavorite(notice);
    final icon = Icon(saved ? Icons.bookmark : Icons.bookmark_border);
    final label = saved ? '찜 해제' : '찜하기';
    final onPressed = model.busy
        ? null
        : () => model.toggleVendorBidFavorite(notice);
    if (showLabel) {
      return OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          backgroundColor: saved ? workspaceSelection : Colors.white,
          foregroundColor: workspaceNavy,
          side: const BorderSide(color: workspaceLine),
        ),
        onPressed: onPressed,
        icon: icon,
        label: Text(label),
      );
    }
    return IconButton(
      style: IconButton.styleFrom(
        backgroundColor: saved ? workspaceSelection : Colors.transparent,
        foregroundColor: saved ? workspaceBlue : workspaceMuted,
        hoverColor: workspaceSelection,
      ),
      onPressed: onPressed,
      tooltip: '$label · ${notice.title}',
      icon: icon,
      isSelected: saved,
    );
  }
}

class _NoticeCard extends StatefulWidget {
  const _NoticeCard({
    required this.notice,
    required this.selected,
    required this.open,
  });

  final VendorBidNotice notice;
  final bool selected;
  final VoidCallback open;

  @override
  State<_NoticeCard> createState() => _NoticeCardState();
}

class _NoticeCardState extends State<_NoticeCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final notice = widget.notice;
    final colors = Theme.of(context).colorScheme;
    final title = Text(
      notice.title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontFamily: 'Pretendard',
        fontSize: 18,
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
          notice.field,
          style: const TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 13,
            color: _bidNavy,
          ),
        ),
        if (notice.corrected || widget.selected) ...[
          const SizedBox(height: 7),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              if (notice.corrected)
                const WorkspaceStatus(
                  '변경',
                  tone: WorkspaceStatusTone.attention,
                ),
              if (widget.selected)
                const Text(
                  '선택됨',
                  style: TextStyle(
                    fontFamily: 'Pretendard',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _bidNavy,
                  ),
                ),
            ],
          ),
        ],
      ],
    );
    final deadline = _CardDeadline(notice);
    final a11y = [
      notice.title,
      notice.agency,
      notice.field,
      if (notice.corrected) '변경',
      if (notice.deadline == null)
        '마감일 확인 필요'
      else
        '제출 마감 ${_date(notice.deadline)} 한국시간',
      notice.status.label,
    ].join(', ');

    return Semantics(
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
        color: widget.selected ? workspaceSelection : colors.surface,
        child: Stack(
          children: [
            InkWell(
              onTap: widget.open,
              onFocusChange: (focused) => setState(() => _focused = focused),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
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
  }
}

class _CardDeadline extends StatelessWidget {
  const _CardDeadline(this.notice);
  final VendorBidNotice notice;

  @override
  Widget build(BuildContext context) {
    final closes = notice.deadline;
    final colors = Theme.of(context).colorScheme;
    final label = TextStyle(
      fontFamily: 'Pretendard',
      fontSize: 13,
      color: colors.onSurfaceVariant,
      height: 1.3,
    );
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
