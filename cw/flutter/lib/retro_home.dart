import 'package:flutter/material.dart';

import 'retro_style.dart';
import 'workspace.dart';

const _ink = RetroStyle.ink;
const _blue = RetroStyle.blue;
const _glacier = RetroStyle.ice;
const _lime = RetroStyle.lime;
const _muted = Color(0xff455576);
const _line = Color(0xffb0bdd1);
const _digits = [FontFeature.tabularFigures()];

typedef _Data = Map<String, dynamic>;
typedef _Tool = ({IconData icon, String label, String route});
typedef _Job = ({
  String id,
  String title,
  String stage,
  String company,
  DateTime? due,
});

List<_Data> _records(dynamic value) => value is List
    ? value
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList()
    : [];
String _text(dynamic value) => value is String ? value.trim() : '';
DateTime? _instant(dynamic value) => DateTime.tryParse(_text(value));
String _stage(_Data row) => _text(row['effectiveStatus'] ?? row['status']);
String _stageLabel(String status) => switch (status) {
  'draft' => '작성 중',
  'open' => '접수 중',
  'review' => '심사 중',
  'closed' => '종료',
  'submitted' => '제출 완료',
  'revision_requested' => '보완 요청',
  'withdrawn' => '철회',
  _ => '상태 확인',
};

String _deadline(DateTime? time) {
  if (time == null) return '마감 미정';
  final korea = time.toUtc().add(const Duration(hours: 9));
  return '${korea.year}.${korea.month.toString().padLeft(2, '0')}.${korea.day.toString().padLeft(2, '0')}';
}

class RetroHome extends StatefulWidget {
  const RetroHome({required this.workspace, required this.navigate, super.key});
  final Workspace workspace;
  final ValueChanged<String> navigate;

  @override
  State<RetroHome> createState() => _RetroHomeState();
}

class _RetroHomeState extends State<RetroHome> {
  int _tab = 0;

  @override
  void didUpdateWidget(RetroHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workspace != widget.workspace) _tab = 0;
  }

  List<_Job> _jobs(bool buyer) {
    final workspace = widget.workspace;
    final tenders = _records(
      workspace.data['rfps'],
    ).where((r) => _text(r['id']).isNotEmpty);
    if (!buyer && _tab == 2) {
      final byId = {for (final r in tenders) r['id']: r};
      final folder = _records(
        workspace.data['bidFolder'],
      )..sort((a, b) => _text(b['updatedAt']).compareTo(_text(a['updatedAt'])));
      return [
        for (final item in folder)
          if (_text(item['rfpId']).isNotEmpty)
            (
              id: _text(item['rfpId']),
              title: _text(item['title'] ?? byId[item['rfpId']]?['title']),
              stage: _text(item['status']),
              company: _text(byId[item['rfpId']]?['buyerName']),
              due: _instant(byId[item['rfpId']]?['due']),
            ),
      ];
    }
    final filtered = tenders
        .where((r) {
          final stage = _stage(r);
          if (buyer) {
            if (r['buyerId'] != null && r['buyerId'] != workspace.orgId) {
              return false;
            }
            return switch (_tab) {
              1 => stage == 'review',
              2 => stage == 'open',
              3 => stage == 'draft',
              _ => {'open', 'review', 'draft'}.contains(stage),
            };
          }
          final invitees = r['invited'];
          return stage == 'open' &&
              (_tab != 1 ||
                  (invitees is List && invitees.contains(workspace.orgId)));
        })
        .map(
          (r) => (
            id: _text(r['id']),
            title: _text(r['title']),
            stage: _stage(r),
            company: _text(r[buyer ? 'category' : 'buyerName']),
            due: _instant(r['due']),
          ),
        )
        .toList();
    int rank(_Job job) => switch (job.stage) {
      'review' => 0,
      'open' => 1,
      _ => 2,
    };
    filtered.sort((a, b) {
      if (buyer && _tab == 0) {
        final priority = rank(a).compareTo(rank(b));
        if (priority != 0) return priority;
      }
      if (a.due == null || b.due == null) {
        if (a.due != b.due) return a.due == null ? 1 : -1;
        return a.title.compareTo(b.title);
      }
      final order = a.due!.compareTo(b.due!);
      return order != 0 ? order : a.title.compareTo(b.title);
    });
    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final buyer = widget.workspace.role == 'buyer';
    final org = _text(widget.workspace.data['orgName']);
    final records = _jobs(buyer);
    final tabs = buyer
        ? ['진행 전체', '심사 중', '접수 중', '작성 중']
        : ['참여 가능', '초대 공고', '내 제안'];
    final tools = buyer
        ? <_Tool>[
            (
              icon: Icons.rule_folder_outlined,
              label: '제안서 심사',
              route: 'review',
            ),
            (icon: Icons.domain_outlined, label: '운영기업 찾기', route: 'directory'),
            (
              icon: Icons.folder_copy_outlined,
              label: '자료실',
              route: 'resources',
            ),
          ]
        : <_Tool>[
            (
              icon: Icons.folder_shared_outlined,
              label: '우리 회사 제안서',
              route: 'review',
            ),
            (
              icon: Icons.fact_check_outlined,
              label: '주력분야 검증',
              route: 'specialty',
            ),
            (
              icon: Icons.storefront_outlined,
              label: '회사 홍보 관리',
              route: 'directory',
            ),
            (
              icon: Icons.campaign_outlined,
              label: '홍보 구독',
              route: 'promotionBilling',
            ),
          ];
    final title = buyer ? '입찰 업무함' : '입찰 참여함';
    final inbox = _PortalPanel(
      title: buyer ? '진행 중인 입찰' : '공고와 제안서',
      icon: Icons.inbox_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            color: const Color(0xffeff5fc),
            child: Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (var i = 0; i < tabs.length; i++)
                  _FolderTab(
                    label: tabs[i],
                    selected: _tab == i,
                    onTap: () => setState(() => _tab = i),
                  ),
              ],
            ),
          ),
          if (records.isEmpty)
            Padding(
              padding: const EdgeInsets.all(22),
              child: Text(
                (buyer
                    ? [
                        '진행 중인 입찰이 없습니다.',
                        '심사 중인 입찰이 없습니다.',
                        '접수 중인 입찰이 없습니다.',
                        '작성 중인 입찰이 없습니다.',
                      ]
                    : [
                        '현재 참여할 수 있는 공고가 없습니다.',
                        '현재 초대받은 공고가 없습니다.',
                        '우리 회사가 작성하거나 제출한 제안서가 없습니다.',
                      ])[_tab],
                style: const TextStyle(color: _muted),
              ),
            )
          else
            for (final item in records.take(6))
              _InboxRow(
                job: item,
                open: () => widget.navigate('bidOpen:${item.id}'),
              ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: _line)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '총 ${records.length}건',
                    style: const TextStyle(
                      fontSize: 12,
                      color: _muted,
                      fontFeatures: _digits,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => widget.navigate(
                    (buyer && _tab == 1) || (!buyer && _tab == 2)
                        ? 'review'
                        : 'bids',
                  ),
                  iconAlignment: IconAlignment.end,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                  label: const Text('전체 목록'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    final shortcuts = _PortalPanel(
      title: '업무 바로가기',
      icon: Icons.widgets_outlined,
      secondary: true,
      child: Column(
        children: [
          for (final (i, tool) in tools.indexed) ...[
            if (i > 0) const Divider(height: 1, color: _line),
            InkWell(
              onTap: () => widget.navigate(tool.route),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 15,
                ),
                child: Row(
                  children: [
                    Icon(tool.icon, color: _blue, size: 21),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        tool.label,
                        style: const TextStyle(
                          color: _ink,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    const Icon(Icons.chevron_right, size: 16, color: _muted),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Colors.white, _glacier, Color(0xffc0d8ff)],
            ),
            border: Border.all(color: _line),
            borderRadius: BorderRadius.circular(12),
          ),
          child: LayoutBuilder(
            builder: (context, size) {
              final header = Row(
                children: [
                  const ExcludeSemantics(
                    child: SizedBox(
                      width: 50,
                      height: 47,
                      child: CustomPaint(painter: _InboxMark()),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: TextStyle(
                              color: _ink,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -1.3,
                              fontSize: size.maxWidth > 500 ? 42 : 31,
                              height: 1.18,
                            ),
                          ),
                        ),
                        if (org.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            org,
                            style: const TextStyle(color: _muted, fontSize: 14),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              );
              final start = FilledButton.icon(
                onPressed: () => widget.navigate(buyer ? 'bidNew' : 'bids'),
                style: FilledButton.styleFrom(
                  backgroundColor: _lime,
                  foregroundColor: _ink,
                  minimumSize: const Size(44, 46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(7),
                    side: const BorderSide(color: _ink),
                  ),
                ),
                icon: Icon(
                  buyer ? Icons.note_add_outlined : Icons.search_rounded,
                  size: 18,
                ),
                label: Text(buyer ? '입찰 작성' : '입찰공고 찾기'),
              );
              if (size.maxWidth >=
                  600 * MediaQuery.textScalerOf(context).scale(14) / 14) {
                return Row(
                  children: [
                    Expanded(child: header),
                    const SizedBox(width: 14),
                    start,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [header, const SizedBox(height: 14), start],
              );
            },
          ),
        ),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (context, size) {
            if (size.maxWidth >=
                770 * MediaQuery.textScalerOf(context).scale(14) / 14) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: inbox),
                  const SizedBox(width: 16),
                  SizedBox(width: 218, child: shortcuts),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [inbox, const SizedBox(height: 16), shortcuts],
            );
          },
        ),
      ],
    );
  }
}

class _PortalPanel extends StatelessWidget {
  const _PortalPanel({
    required this.title,
    required this.icon,
    required this.child,
    this.secondary = false,
  });
  final String title;
  final IconData icon;
  final Widget child;
  final bool secondary;
  @override
  Widget build(BuildContext context) {
    final fore = secondary ? _ink : Colors.white;
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(9),
        side: const BorderSide(color: _line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: secondary
                    ? const [Colors.white, Color(0xffe8edf5), Color(0xffc7d3e4)]
                    : const [Color(0xff385aea), _blue, Color(0xff233ab2)],
              ),
            ),
            child: Row(
              children: [
                Icon(icon, color: fore, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: TextStyle(
                        color: fore,
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _FolderTab extends StatelessWidget {
  const _FolderTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: selected ? Colors.white : _ink,
        backgroundColor: selected ? _ink : Colors.transparent,
        minimumSize: const Size(40, 40),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        animationDuration: Duration.zero,
        tapTargetSize: MaterialTapTargetSize.padded,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: selected ? Colors.white : _ink,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

class _InboxRow extends StatelessWidget {
  const _InboxRow({required this.job, required this.open});
  final _Job job;
  final VoidCallback open;
  @override
  Widget build(BuildContext context) {
    final isReview = job.stage == 'review' || job.stage == 'revision_requested';
    final tag = DecoratedBox(
      decoration: BoxDecoration(
        color: isReview ? _lime : _glacier,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        child: Text(
          _stageLabel(job.stage),
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 12,
            color: _ink,
          ),
        ),
      ),
    );
    final title = Text(
      job.title.isEmpty ? '제목 미등록' : job.title,
      style: const TextStyle(
        color: _ink,
        fontWeight: FontWeight.w700,
        fontSize: 15,
      ),
    );
    final date = _deadline(job.due);
    final deadline = Text(
      job.due == null ? date : '마감 $date',
      style: const TextStyle(
        fontSize: 12,
        color: _muted,
        fontFeatures: _digits,
      ),
    );
    const next = Icon(Icons.chevron_right_rounded, color: _muted, size: 20);
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: _line)),
      ),
      child: InkWell(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: LayoutBuilder(
            builder: (context, size) {
              if (size.maxWidth >=
                  485 * MediaQuery.textScalerOf(context).scale(14) / 14) {
                return Row(
                  children: [
                    SizedBox(
                      width: 68,
                      child: Align(alignment: Alignment.centerLeft, child: tag),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          title,
                          if (job.company.isNotEmpty)
                            Text(
                              job.company,
                              style: const TextStyle(
                                color: _muted,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    deadline,
                    const SizedBox(width: 5),
                    next,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 9,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [tag, deadline],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(child: title),
                      const SizedBox(width: 4),
                      next,
                    ],
                  ),
                  if (job.company.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      job.company,
                      style: const TextStyle(color: _muted, fontSize: 12),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

// A bespoke 16-unit document tray. The two stepped sheets and tray lip stay
// identifiable at the portal's smallest size without an external artwork.
class _InboxMark extends CustomPainter {
  const _InboxMark();
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 18, sy = size.height / 16;
    canvas.scale(sx, sy);
    final paint = Paint()..isAntiAlias = false;
    void rect(double x, double y, double w, double h, Color c) {
      canvas.drawRect(Rect.fromLTWH(x, y, w, h), paint..color = c);
    }

    rect(7, 0, 8, 10, _ink);
    rect(8, 1, 6, 8, _lime);
    rect(3, 2, 9, 11, _ink);
    rect(4, 3, 7, 9, Colors.white);
    rect(5, 5, 4, 1, _blue);
    rect(5, 7, 5, 1, _blue);
    rect(1, 11, 2, 3, _ink);
    rect(15, 10, 2, 4, _ink);
    rect(0, 13, 18, 2, _ink);
    rect(2, 15, 14, 1, _ink);
    rect(2, 10, 3, 3, _blue);
    rect(5, 11, 8, 2, _blue);
    rect(13, 10, 2, 3, _blue);
    rect(2, 13, 14, 1, const Color(0xff8cafff));
  }

  @override
  bool shouldRepaint(_InboxMark oldDelegate) => false;
}
