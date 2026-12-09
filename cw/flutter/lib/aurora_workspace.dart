import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'aurora_style.dart';
import 'workspace.dart';

typedef AuroraDestination = ({String id, String name, IconData icon});

class AuroraWorkspace extends StatelessWidget {
  const AuroraWorkspace({
    required this.workspace,
    required this.current,
    required this.onHome,
    required this.navigate,
    required this.scroll,
    required this.screen,
    required this.primary,
    required this.operations,
    required this.account,
    required this.designMenu,
    required this.companyMenu,
    this.togglePaid,
    super.key,
  });

  final Workspace workspace;
  final String current;
  final VoidCallback onHome;
  final ValueChanged<String> navigate;
  final ScrollController scroll;
  final Widget screen, designMenu, companyMenu;
  final List<AuroraDestination> primary, operations, account;
  final VoidCallback? togglePaid;

  @override
  Widget build(BuildContext context) {
    final buyer = workspace.role == 'buyer';
    final role = buyer ? '사용기업' : '운영기업';
    final company = workspace.data['orgName']?.toString() ?? '';
    final preview = workspace.data['preview'] == true;
    final paid = workspace.data['instantAccess'] == true;
    final title = [
      ...primary,
      ...operations,
      ...account,
    ].where((d) => d.id == current).firstOrNull?.name;
    final wide = MediaQuery.sizeOf(context).width >= 920;
    return Scaffold(
      body: AuroraMesh(
        child: SafeArea(
          child: Row(
            children: [
              if (wide)
                _AuroraRail(
                  current: current,
                  primary: primary,
                  operations: operations,
                  onHome: onHome,
                  navigate: navigate,
                  paid: paid,
                  togglePaid: togglePaid,
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      height: 75,
                      padding: EdgeInsets.symmetric(horizontal: wide ? 32 : 12),
                      decoration: const BoxDecoration(
                        color: Color(0x9affffff),
                        border: Border(
                          bottom: BorderSide(color: Color(0xc8ffffff)),
                        ),
                      ),
                      child: Row(
                        children: [
                          if (!wide) ...[
                            AuroraBrand(onHome: onHome),
                            const SizedBox(width: 12),
                          ],
                          Expanded(
                            child: Text(
                              wide
                                  ? '$role  /  ${title ?? (paid ? '유료 기능 체험' : '업무 공간')}'
                                  : role,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AuroraStyle.muted,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (preview && wide)
                            Padding(
                              padding: const EdgeInsets.only(right: 14),
                              child: Text(
                                paid ? '예시 데이터 · 유료 체험 중' : '예시 데이터',
                                style: const TextStyle(
                                  color: AuroraStyle.muted,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          Flexible(flex: wide ? 0 : 1, child: designMenu),
                          if (wide) ...[
                            const SizedBox(width: 10),
                            IconButton(
                              onPressed: workspace.loading
                                  ? null
                                  : workspace.refresh,
                              tooltip: '업무 데이터 새로고침',
                              icon: const Icon(Icons.refresh_rounded, size: 21),
                            ),
                            IconButton(
                              onPressed: () => navigate('notifications'),
                              tooltip: '알림',
                              icon: const Icon(
                                Icons.notifications_none_rounded,
                                size: 22,
                              ),
                            ),
                          ],
                          companyMenu,
                        ],
                      ),
                    ),
                    if (!wide)
                      SizedBox(
                        height: 52,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          children: [
                            for (final item in primary)
                              Padding(
                                padding: const EdgeInsets.only(right: 4),
                                child: TextButton(
                                  onPressed: () => navigate(item.id),
                                  style: TextButton.styleFrom(
                                    backgroundColor: current == item.id
                                        ? AuroraStyle.lavender
                                        : null,
                                  ),
                                  child: Text(item.name),
                                ),
                              ),
                          ],
                        ),
                      ),
                    if (workspace.error case final error?)
                      Material(
                        color: Theme.of(context).colorScheme.errorContainer,
                        child: ListTile(
                          title: Text(error.message),
                          trailing: TextButton(
                            onPressed: workspace.refresh,
                            child: const Text('다시 시도'),
                          ),
                        ),
                      ),
                    Expanded(
                      child: Scrollbar(
                        controller: scroll,
                        child: SingleChildScrollView(
                          controller: scroll,
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1340),
                              child: Padding(
                                padding: EdgeInsets.fromLTRB(
                                  wide ? 32 : 14,
                                  wide ? 30 : 17,
                                  wide ? 32 : 14,
                                  46,
                                ),
                                child: current == 'home'
                                    ? screen
                                    : AuroraPanel(
                                        padding: EdgeInsets.all(wide ? 28 : 14),
                                        child: screen,
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (company.isNotEmpty && wide)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 32,
                          vertical: 8,
                        ),
                        decoration: const BoxDecoration(
                          color: Color(0x97ffffff),
                          border: Border(
                            top: BorderSide(color: Color(0xd0ffffff)),
                          ),
                        ),
                        child: Text(
                          company,
                          style: const TextStyle(
                            color: AuroraStyle.muted,
                            fontSize: 11,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AuroraRail extends StatelessWidget {
  const _AuroraRail({
    required this.current,
    required this.primary,
    required this.operations,
    required this.onHome,
    required this.navigate,
    required this.paid,
    required this.togglePaid,
  });
  final String current;
  final List<AuroraDestination> primary, operations;
  final VoidCallback onHome;
  final ValueChanged<String> navigate;
  final bool paid;
  final VoidCallback? togglePaid;

  @override
  Widget build(BuildContext context) => Container(
    width: 238,
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xff252749), Color(0xff15172d), Color(0xff22213b)],
        stops: [0, .57, 1],
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 75,
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.only(left: 20),
          child: AuroraBrand(onHome: onHome, onDark: true),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 15, 12, 16),
            children: [
              for (final (name, destinations) in [
                ('업무', primary),
                ('업무 지원', operations),
              ]) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(11, 10, 0, 9),
                  child: Text(
                    name,
                    style: const TextStyle(
                      color: Color(0xffc2bedb),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                for (final d in destinations)
                  Semantics(
                    selected: current == d.id,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: TextButton(
                        onPressed: () => navigate(d.id),
                        style: TextButton.styleFrom(
                          foregroundColor: current == d.id
                              ? Colors.white
                              : const Color(0xffdfdcf1),
                          backgroundColor: current == d.id
                              ? const Color(0xff454268)
                              : Colors.transparent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 9,
                          ),
                          minimumSize: const Size(0, 44),
                        ),
                        child: Row(
                          children: [
                            if (current == d.id)
                              AuroraIcon(d.icon, size: 27, onDark: true)
                            else
                              SizedBox(
                                width: 27,
                                height: 27,
                                child: Icon(d.icon, size: 18),
                              ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                d.name,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: current == d.id
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                ),
                                textAlign: TextAlign.start,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (name == '업무') const SizedBox(height: 11),
              ],
            ],
          ),
        ),
        if (togglePaid != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 15),
            child: OutlinedButton.icon(
              onPressed: togglePaid,
              icon: Icon(
                paid ? Icons.swap_horiz_rounded : Icons.bolt_rounded,
                size: 18,
              ),
              style: OutlinedButton.styleFrom(
                backgroundColor: const Color(0xff2f2d4c),
                foregroundColor: const Color(0xfff2edff),
                side: const BorderSide(color: Color(0xff6a648a)),
              ),
              label: Text(paid ? '기본 체험으로 전환' : '유료 기능 체험'),
            ),
          ),
      ],
    ),
  );
}

Iterable<Map> _rows(Object? input) =>
    input is List ? input.whereType<Map>() : const Iterable<Map>.empty();

String _status(Map row) =>
    (row['effectiveStatus'] ?? row['status'] ?? '').toString();

class AuroraHome extends StatelessWidget {
  const AuroraHome({
    required this.workspace,
    required this.navigate,
    super.key,
  });
  final Workspace workspace;
  final ValueChanged<String> navigate;

  @override
  Widget build(BuildContext context) {
    final buyer = workspace.role == 'buyer';
    final rfps = _rows(workspace.data['rfps']).toList();
    final open = rfps.where((row) => _status(row) == 'open').toList();
    final underReview = rfps.where((row) => _status(row) == 'review').toList();
    final folder = _rows(workspace.data['bidFolder']).toList();
    final submitted = folder.where((row) => _status(row) == 'submitted');
    final revision = folder.where(
      (row) => _status(row) == 'revision_requested',
    );
    final reviewed = underReview.firstOrNull;
    final receivedCount = rfps.fold<int>(
      0,
      (sum, row) => sum + ((row['submittedCount'] as num?)?.toInt() ?? 0),
    );
    final points = buyer
        ? [
            ('접수 중', open.length, AuroraStyle.lavender),
            ('심사 중', underReview.length, AuroraStyle.mint),
            ('접수 제안서', receivedCount, AuroraStyle.coral),
          ]
        : [
            ('공고 접수 중', open.length, AuroraStyle.lavender),
            ('제출 완료', submitted.length, AuroraStyle.mint),
            ('보완 요청', revision.length, AuroraStyle.coral),
          ];
    final queue = buyer ? [...underReview, ...open] : folder;
    final shortcut = buyer
        ? [
            (Icons.storefront_outlined, '운영기업 홍보관', 'directory'),
            (Icons.rule_rounded, '제안서 심사', 'review'),
            (Icons.menu_book_outlined, '자료실·커뮤니티', 'resources'),
          ]
        : [
            (Icons.verified_outlined, '주력분야 검증', 'specialty'),
            (Icons.storefront_outlined, '우리 회사 홍보', 'directory'),
            (Icons.campaign_outlined, '홍보 구독', 'promotionBilling'),
          ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    buyer ? '입찰 운영 현황' : '입찰 참여 현황',
                    style: const TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -1.1,
                      height: 1.2,
                    ),
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  buyer
                      ? '발주 진행 상황과 접수된 제안서를 확인하세요.'
                      : '진행 중인 공고와 제출한 제안의 상태를 확인하세요.',
                  style: const TextStyle(
                    color: AuroraStyle.muted,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
            FilledButton.icon(
              onPressed: () => navigate(buyer ? 'bidNew' : 'bids'),
              icon: Icon(
                buyer ? Icons.add_rounded : Icons.arrow_outward_rounded,
                size: 20,
              ),
              label: Text(buyer ? '제안 요청 만들기' : '입찰공고 보기'),
            ),
          ],
        ),
        const SizedBox(height: 25),
        _BentoPair(
          first: _WorkChart(points: points),
          second: _FocusPanel(
            buyer: buyer,
            title: (buyer ? reviewed : open.firstOrNull)?['title']?.toString(),
            open: () {
              final next = buyer ? reviewed : open.firstOrNull;
              navigate(
                next == null
                    ? (buyer ? 'review' : 'bids')
                    : '${buyer ? 'review' : 'bidOpen'}:${next['id']}',
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        _BentoPair(
          first: AuroraPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(buyer ? '진행 중인 발주' : '최근 제출 기록', style: _panelTitle),
                const SizedBox(height: 8),
                if (queue.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    child: Text(buyer ? '진행 중인 발주가 없습니다.' : '아직 제출 기록이 없습니다.'),
                  ),
                for (final row in queue.take(3))
                  ListTile(
                    minTileHeight: 57,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 2),
                    title: Text(
                      row['title']?.toString() ?? '제목 없음',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    subtitle: Text(switch (_status(row)) {
                      'open' => '접수 중',
                      'review' => '심사 중',
                      'submitted' => '제출 완료',
                      'revision_requested' => '보완 요청',
                      'draft' => '작성 중',
                      'withdrawn' => '제출 철회',
                      _ => '진행 상태 확인',
                    }),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => navigate(
                      '${!buyer || _status(row) == 'review' ? 'review' : 'bidOpen'}:${row['id'] ?? row['rfpId']}',
                    ),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => navigate(buyer ? 'bids' : 'review'),
                    child: Text(buyer ? '발주 관리 열기' : '입찰 폴더 열기'),
                  ),
                ),
              ],
            ),
          ),
          second: AuroraPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('업무 바로가기', style: _panelTitle),
                const SizedBox(height: 10),
                for (final (icon, label, dest) in shortcut)
                  ListTile(
                    minTileHeight: 54,
                    contentPadding: EdgeInsets.zero,
                    leading: AuroraIcon(icon, size: 34),
                    title: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    trailing: const Icon(Icons.arrow_outward_rounded, size: 16),
                    onTap: () => navigate(dest),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

const _panelTitle = TextStyle(
  fontSize: 19,
  fontWeight: FontWeight.w700,
  letterSpacing: -.3,
);

class _BentoPair extends StatelessWidget {
  const _BentoPair({required this.first, required this.second});
  final Widget first, second;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (box.maxWidth < 680) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first, const SizedBox(height: 16), second],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 8, child: first),
          const SizedBox(width: 16),
          Expanded(flex: 5, child: second),
        ],
      );
    },
  );
}

class _FocusPanel extends StatelessWidget {
  const _FocusPanel({
    required this.buyer,
    required this.title,
    required this.open,
  });
  final bool buyer;
  final String? title;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 297),
    padding: const EdgeInsets.all(23),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      gradient: const RadialGradient(
        center: Alignment(.91, -1.12),
        radius: 1.16,
        colors: [Color(0xff625387), Color(0xff292647), AuroraStyle.midnight],
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AuroraIcon(
          buyer ? Icons.rule_rounded : Icons.assignment_outlined,
          onDark: true,
          size: 48,
        ),
        const SizedBox(height: 21),
        Text(
          buyer ? '다음 심사' : '열려 있는 공고',
          style: _panelTitle.copyWith(color: Colors.white),
        ),
        const SizedBox(height: 10),
        Text(
          title ?? (buyer ? '심사 중인 발주가 없습니다.' : '현재 접수 중인 공고가 없습니다.'),
          style: const TextStyle(
            color: Color(0xffe8e2fb),
            fontSize: 14,
            height: 1.6,
          ),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: open,
          style: FilledButton.styleFrom(
            backgroundColor: AuroraStyle.lavender,
            foregroundColor: AuroraStyle.midnight,
          ),
          label: Text(buyer ? '심사 화면 열기' : '공고 확인하기'),
          icon: const Icon(Icons.arrow_outward_rounded, size: 17),
          iconAlignment: IconAlignment.end,
        ),
      ],
    ),
  );
}

class _WorkChart extends StatelessWidget {
  const _WorkChart({required this.points});
  final List<(String, int, Color)> points;

  @override
  Widget build(BuildContext context) {
    final max = points.map((p) => p.$2).fold(1, math.max);
    return AuroraPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('업무 집계', style: _panelTitle),
          const SizedBox(height: 7),
          const Text(
            '현재 업무 공간에 표시된 건수',
            style: TextStyle(color: AuroraStyle.muted, fontSize: 12),
          ),
          const SizedBox(height: 9),
          SizedBox(
            height: 166,
            child: Row(
              children: [
                for (final (name, count, tone) in points)
                  Expanded(
                    child: Semantics(
                      label: '$name $count건',
                      excludeSemantics: true,
                      child: Column(
                        children: [
                          Text(
                            '$count건',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          Expanded(
                            child: CustomPaint(
                              size: const Size(88, double.infinity),
                              painter: _IsoColumn(count / max, tone),
                            ),
                          ),
                          Text(
                            name,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AuroraStyle.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

class _IsoColumn extends CustomPainter {
  const _IsoColumn(this.fraction, this.tone);
  final double fraction;
  final Color tone;

  @override
  void paint(Canvas canvas, Size size) {
    const depth = Offset(18, -10);
    final baseline = size.height - 15;
    final left = Offset(size.width * .19, baseline);
    final right = Offset(size.width * .67, baseline);
    final floor = Path()
      ..moveTo(left.dx - 9, left.dy)
      ..lineTo(right.dx + 6, right.dy)
      ..lineTo(right.dx + depth.dx + 9, right.dy + depth.dy)
      ..lineTo(left.dx + depth.dx - 6, left.dy + depth.dy)
      ..close();
    canvas.drawPath(floor, Paint()..color = const Color(0xffeae7f7));
    if (fraction == 0) return;
    final lift = Offset(0, -fraction * (baseline - 12));
    void face(List<Offset> vertices, Color color) {
      canvas.drawPath(
        Path()..addPolygon(vertices, true),
        Paint()..color = color,
      );
    }

    face([
      right,
      right + depth,
      right + depth + lift,
      right + lift,
    ], Color.lerp(tone, AuroraStyle.midnight, .32)!);
    face([
      left,
      right,
      right + lift,
      left + lift,
    ], Color.lerp(tone, AuroraStyle.midnight, .11)!);
    face([
      left + lift,
      right + lift,
      right + lift + depth,
      left + lift + depth,
    ], Color.lerp(tone, Colors.white, .36)!);
  }

  @override
  bool shouldRepaint(_IsoColumn oldDelegate) =>
      oldDelegate.fraction != fraction || oldDelegate.tone != tone;
}
