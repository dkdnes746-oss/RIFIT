import 'package:flutter/material.dart';

import 'workspace.dart';

const _chartColors = [
  Color(0xff006b60),
  Color(0xff52798d),
  Color(0xffa46441),
  Color(0xff395670),
  Color(0xff78674f),
  Color(0xff846686),
  Color(0xff417c6f),
  Color(0xff795948),
];

Map<String, dynamic> _map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : const {};
List<Map<String, dynamic>> _rows(Object? value) =>
    value is List ? value.whereType<Map>().map(_map).toList() : const [];
List<String> _strings(Object? value) =>
    value is List ? value.whereType<String>().toList() : const [];
String _value(Object? value, [String fallback = '']) =>
    value == null || value.toString().isEmpty ? fallback : value.toString();
String _error(Object error) => error.toString().replaceFirst('Exception: ', '');

class DirectoryPage extends StatefulWidget {
  const DirectoryPage({
    super.key,
    required this.workspace,
    required this.navigate,
    this.initialCategory = '',
  });

  final String initialCategory;
  final Workspace workspace;
  final void Function(String) navigate;

  @override
  State<DirectoryPage> createState() => _DirectoryPageState();
}

class _DirectoryPageState extends State<DirectoryPage> {
  Map<String, dynamic>? _search;
  Map<String, dynamic>? _detail;
  Map<String, dynamic>? _report;
  String _category = '';
  String _region = '';
  String? _searchError;
  final Set<String> _recordedSponsors = {};
  final List<Map<String, dynamic>> _extraFavorites = [];
  String? _favoriteCursor;
  bool _favoritesPaged = false;
  bool _detailSaved = false;
  String _searchedCategory = '';
  String _searchedRegion = '';
  final ScrollController _scroll = ScrollController();
  bool _favoritesOnly = false;
  bool _busy = false;
  String _scope = '';

  Workspace get _workspace => widget.workspace;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _workspace,
    builder: (context, _) {
      final identity = '${_workspace.role}:${_workspace.orgId}';
      final directory = _map(_workspace.data['directory']);
      if (_scope != identity) {
        _scope = identity;
        _search = null;
        _detail = null;
        _report = null;
        _searchError = null;
        _category =
            _strings(directory['categories']).contains(widget.initialCategory)
            ? widget.initialCategory
            : '';
        _region = '';
        _favoritesOnly = false;
        _recordedSponsors.clear();
        _extraFavorites.clear();
        _favoriteCursor = null;
        _favoritesPaged = false;
        _detailSaved = false;
        _searchedCategory = '';
        _searchedRegion = '';
        _busy = false;
        if (_category.isNotEmpty && _workspace.role == 'buyer') {
          _search = {
            'operators': _rows(
              directory['operators'],
            ).where((row) => row['category'] == _category).toList(),
            'sponsors': _rows(
              directory['sponsors'],
            ).where((row) => row['category'] == _category).toList(),
          };
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _scope == identity) _load();
          });
        }
      }
      return SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final spacious = constraints.maxWidth >= 760;
            return SingleChildScrollView(
              controller: _scroll,
              padding: EdgeInsets.fromLTRB(
                spacious ? 36 : 18,
                spacious ? 36 : 22,
                spacious ? 36 : 18,
                32,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1080),
                  child: _workspace.role == 'operator'
                      ? _Promotion(
                          key: ValueKey(identity),
                          workspace: _workspace,
                          directory: directory,
                          navigate: widget.navigate,
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_searchError != null) ...[
                              _Notice(message: _searchError!),
                              const SizedBox(height: 14),
                            ],
                            if (_busy)
                              const LinearProgressIndicator(minHeight: 2),
                            if (_detail != null)
                              _buildDetail(directory)
                            else
                              _buildCatalog(directory, spacious),
                          ],
                        ),
                ),
              ),
            );
          },
        ),
      );
    },
  );

  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    final scope = _scope;
    setState(() {
      _busy = true;
      _searchError = null;
    });
    try {
      await work();
    } catch (error) {
      if (mounted && _scope == scope) {
        final message = _error(error);
        setState(() => _searchError = message);
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(SnackBar(content: Text(message)));
      }
    } finally {
      if (mounted && _scope == scope) setState(() => _busy = false);
    }
  }

  Future<void> _load({bool more = false}) => _run(() async {
    final scope = _scope;
    final category = more ? _searchedCategory : _category;
    final region = more ? _searchedRegion : _region;
    final previous = _search ?? _map(_workspace.data['directory']);
    final result = _map(
      await _workspace.act('directory.search', {
        'category': category,
        'region': region,
        if (more) 'after': previous['nextCursor'],
      }),
    );
    if (!mounted || _scope != scope) return;
    setState(() {
      _searchedCategory = category;
      _searchedRegion = region;
      _search = more
          ? {
              ...previous,
              'operators': [
                ..._rows(previous['operators']),
                ..._rows(result['operators']),
              ],
              'nextCursor': result['nextCursor'],
            }
          : result;
    });
  });

  Future<void> _open(Map<String, dynamic> company, {bool ad = false}) =>
      _run(() async {
        final scope = _scope;
        final response = _map(
          await _workspace.act('directory.detail', {
            'operatorId': company['id'],
            if (ad) 'ad': true,
          }),
        );
        if (!mounted || _scope != scope) return;
        setState(() {
          _detail = _map(response['profile']);
          _detailSaved = response['saved'] == true;
          _report = null;
        });
        if (_scroll.hasClients) _scroll.jumpTo(0);
      });

  Future<void> _favorite(String id, bool saved) => _run(() async {
    final scope = _scope;
    await _workspace.act('directory.favorite', {
      'operatorId': id,
      'saved': saved,
    });
    if (!mounted || _scope != scope) return;
    setState(() {
      if (_detail?['id'] == id) _detailSaved = saved;
      if (!saved) _extraFavorites.removeWhere((item) => item['id'] == id);
    });
  });

  Future<void> _moreFavorites(String cursor) => _run(() async {
    final scope = _scope;
    final result = _map(
      await _workspace.act('directory.favoritesList', {'after': cursor}),
    );
    if (!mounted || _scope != scope) return;
    setState(() {
      _extraFavorites.addAll(_rows(result['favorites']));
      _favoriteCursor = _value(result['favoriteNextCursor']);
      _favoritesPaged = true;
    });
  });

  Future<void> _loadReport(String id) => _run(() async {
    final scope = _scope;
    final value = _map(
      await _workspace.act('directory.finance', {'operatorId': id}),
    );
    if (mounted && _scope == scope && _detail?['id'] == id) {
      setState(() => _report = value);
    }
  });

  void _trackAds(List<Map<String, dynamic>> ads) {
    final pending = ads
        .map((item) => _value(item['id']))
        .where((value) => value.isNotEmpty && _recordedSponsors.add(value))
        .toList();
    if (pending.isEmpty) return;
    final scope = _scope;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _scope != scope || _workspace.role != 'buyer') return;
      try {
        await _workspace.act('directory.impressions', {'operatorIds': pending});
      } catch (error) {
        if (mounted && _scope == scope) {
          setState(() => _searchError = _error(error));
        }
      }
    });
  }

  Widget _buildCatalog(Map<String, dynamic> directory, bool spacious) {
    final results = _search ?? directory;
    final sponsors = _rows(results['sponsors']);
    final favorites = {
      for (final item in [..._rows(directory['favorites']), ..._extraFavorites])
        _value(item['id']): item,
    };
    final favoriteIds = favorites.keys.toSet();
    final nextFavorite = _favoritesPaged
        ? _favoriteCursor ?? ''
        : _value(directory['favoriteNextCursor']);
    if (!_favoritesOnly) _trackAds(sponsors);
    final rows = _favoritesOnly
        ? favorites.values.toList()
        : _rows(results['operators']);
    final filters = _Panel(
      child: LayoutBuilder(
        builder: (context, bounds) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final category = _Select(
            label: '업종',
            value: _category,
            options: _strings(directory['categories']),
            onChanged: (value) => setState(() => _category = value),
          );
          final region = _Select(
            label: '지역',
            value: _region,
            options: _strings(directory['regions']),
            onChanged: (value) => setState(() => _region = value),
          );
          final search = FilledButton.icon(
            onPressed: _busy ? null : () => _load(),
            icon: const Icon(Icons.search_rounded, size: 19),
            label: const Text('조건 검색'),
          );
          if (bounds.maxWidth >= 520 * scale) {
            return Row(
              children: [
                Expanded(child: category),
                const SizedBox(width: 12),
                Expanded(child: region),
                const SizedBox(width: 16),
                search,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (bounds.maxWidth >= 220 * scale)
                Row(
                  children: [
                    Expanded(child: category),
                    const SizedBox(width: 8),
                    Expanded(child: region),
                  ],
                )
              else ...[
                category,
                const SizedBox(height: 10),
                region,
              ],
              const SizedBox(height: 10),
              search,
            ],
          );
        },
      ),
    );
    final tabs = SegmentedButton<bool>(
      segments: const [
        ButtonSegment(value: false, label: Text('업체 검색')),
        ButtonSegment(value: true, label: Text('저장한 후보')),
      ],
      selected: {_favoritesOnly},
      showSelectedIcon: false,
      onSelectionChanged: (value) => setState(() {
        _favoritesOnly = value.single;
        _searchError = null;
      }),
    );
    const title = _Title(
      text: '업체 찾기',
      description: '무료 홍보관에서 주력 분야와 운영 사례를 확인하고, 제안을 받을 후보를 저장하세요.',
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (spacious && MediaQuery.textScalerOf(context).scale(16) < 22)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(child: title),
              const SizedBox(width: 24),
              tabs,
            ],
          )
        else ...[
          title,
          const SizedBox(height: 16),
          Align(alignment: Alignment.centerLeft, child: tabs),
        ],
        if (!_favoritesOnly) ...[
          const SizedBox(height: 19),
          filters,
          if (sponsors.isNotEmpty) ...[
            const SizedBox(height: 30),
            const _SectionTitle(
              text: '광고 운영업체',
              description: '홍보 구독 중인 기업입니다.',
            ),
            const SizedBox(height: 9),
            ...sponsors.map(
              (company) => _companyRow(company, favoriteIds, ad: true),
            ),
          ],
        ],
        const SizedBox(height: 28),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 4,
          children: [
            _SectionTitle(text: _favoritesOnly ? '저장한 운영업체' : '운영업체 검색 결과'),
            Text(
              '표시 중 ${rows.length}곳',
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ],
        ),
        if (_favoritesOnly)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text('저장한 후보는 제안 요청에서 불러올 수 있습니다.'),
          ),
        const SizedBox(height: 9),
        if (rows.isEmpty)
          _Notice(
            message: _favoritesOnly
                ? '아직 저장한 후보가 없습니다. 업체 검색에서 관심 있는 기업을 저장하세요.'
                : '조건에 맞는 운영업체가 없습니다. 업종 또는 지역을 변경해 보세요.',
          ),
        ...rows.map((company) => _companyRow(company, favoriteIds)),
        if (_favoritesOnly && nextFavorite.isNotEmpty) ...[
          const SizedBox(height: 14),
          OutlinedButton(
            onPressed: _busy ? null : () => _moreFavorites(nextFavorite),
            child: const Text('저장한 후보 더 보기'),
          ),
        ],
        if (!_favoritesOnly && results['nextCursor'] != null) ...[
          const SizedBox(height: 14),
          OutlinedButton(
            onPressed: _busy ? null : () => _load(more: true),
            child: const Text('업체 더 보기'),
          ),
        ],
      ],
    );
  }

  Widget _companyRow(
    Map<String, dynamic> company,
    Set<String> favoriteIds, {
    bool ad = false,
  }) {
    final id = _value(company['id']);
    final favorite = favoriteIds.contains(id);
    final verification = _map(company['specialtyVerification']);
    final subtitle = [
      _value(company['category']),
      _value(company['region']),
    ].where((item) => item.isNotEmpty).join(' · ');
    final palette = Theme.of(context).colorScheme;
    final theme = Theme.of(context).textTheme;
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 3,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              _value(company['name'], '등록 운영업체'),
              style: theme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (ad) const _AdLabel(),
          ],
        ),
        if (subtitle.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              subtitle,
              style: theme.bodySmall?.copyWith(color: palette.onSurfaceVariant),
            ),
          ),
        if (ad && _map(company['campaign']).isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(
              _value(_map(company['campaign'])['title']),
              style: TextStyle(
                color: palette.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        if (_value(company['summary']).isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              _value(company['summary']),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.bodyMedium?.copyWith(height: 1.45),
            ),
          ),
      ],
    );
    final label = _VerificationLabel(verification: verification);
    return Material(
      color: ad ? palette.surfaceContainerLow : Colors.transparent,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: palette.outlineVariant)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: InkWell(
                onTap: _busy ? null : () => _open(company, ad: ad),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(ad ? 14 : 4, 14, 3, 14),
                  child: LayoutBuilder(
                    builder: (context, bounds) {
                      if (bounds.maxWidth >= 620 &&
                          MediaQuery.textScalerOf(context).scale(16) < 22) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 3, child: copy),
                            const SizedBox(width: 24),
                            Expanded(
                              flex: 2,
                              child: Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: label,
                              ),
                            ),
                          ],
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [copy, const SizedBox(height: 7), label],
                      );
                    },
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: IconButton(
                tooltip: favorite ? '후보 저장 해제' : '후보 저장',
                onPressed: _busy ? null : () => _favorite(id, !favorite),
                icon: Icon(
                  favorite ? Icons.bookmark : Icons.bookmark_border_rounded,
                ),
                color: favorite ? palette.primary : palette.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetail(Map<String, dynamic> directory) {
    final company = _detail!;
    final id = _value(company['id']);
    final saved = _detailSaved;
    final cases = _rows(company['cases']);
    final campaign = _map(company['campaign']);
    final quota = _map(directory['quota']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton.icon(
          onPressed: () => setState(() {
            _detail = null;
            _report = null;
            _searchError = null;
          }),
          icon: const Icon(Icons.arrow_back_rounded),
          label: const Text('업체 목록'),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, bounds) {
            final title = _Title(
              text: _value(company['name']),
              description: [
                _value(company['category']),
                _value(company['region']),
              ].join(' · '),
            );
            final actions = Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton(
                  onPressed: _busy ? null : () => widget.navigate('bidNew:$id'),
                  child: const Text('제안 요청에 추가'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _favorite(id, !saved),
                  icon: Icon(
                    saved ? Icons.bookmark : Icons.bookmark_border_rounded,
                  ),
                  label: Text(saved ? '저장 해제' : '후보 저장'),
                ),
              ],
            );
            if (bounds.maxWidth >= 690 &&
                MediaQuery.textScalerOf(context).scale(16) < 22) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: title),
                  const SizedBox(width: 16),
                  actions,
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [title, const SizedBox(height: 12), actions],
            );
          },
        ),
        if (_value(company['headline']).isNotEmpty) ...[
          const SizedBox(height: 25),
          _SectionTitle(text: _value(company['headline'])),
        ],
        const SizedBox(height: 9),
        Text(_value(company['summary'])),
        if (campaign.isNotEmpty) ...[
          const SizedBox(height: 20),
          DecoratedBox(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _AdLabel(),
                  const SizedBox(height: 5),
                  Text(
                    _value(campaign['title']),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(_value(campaign['body'])),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 26),
        LayoutBuilder(
          builder: (context, bounds) {
            final revenue = _Panel(
              child: _VerifiedRevenue(
                verification: _map(company['specialtyVerification']),
              ),
            );
            final references = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _SectionTitle(text: '운영 사례'),
                if (cases.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: Text('공개된 운영 사례가 없습니다.'),
                  ),
                for (final item in cases) ...[
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      _value(item['title']),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(_value(item['description'])),
                    ),
                  ),
                  const Divider(),
                ],
              ],
            );
            if (bounds.maxWidth >= 720 &&
                MediaQuery.textScalerOf(context).scale(16) < 22) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: revenue),
                  const SizedBox(width: 24),
                  Expanded(child: references),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [revenue, const SizedBox(height: 20), references],
            );
          },
        ),
        const SizedBox(height: 24),
        const _SectionTitle(
          text: '기업 분석 리포트',
          description:
              '검증된 재무 지표와 업체 등급을 월 3곳까지 무료로 열람할 수 있습니다. 진행 중이거나 심사 중인 내 입찰의 초대·제출 업체는 한도 없이 열람할 수 있습니다.',
        ),
        const SizedBox(height: 12),
        if (quota.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: Text(
              '이번 달 리포트 열람 ${_value(quota['remaining'])}/${_value(quota['limit'])}건 남음',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        if (company['hasFinance'] != true)
          const _Notice(message: '아직 확인된 기업 분석 리포트가 없습니다.')
        else if (_report == null)
          FilledButton.tonal(
            onPressed: _busy ? null : () => _loadReport(id),
            child: const Text('기업 분석 리포트 열기'),
          )
        else
          _FinanceReport(data: _report!),
      ],
    );
  }
}

class _Select extends StatelessWidget {
  const _Select({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.allowAny = true,
  });

  final String label;
  final String value;
  final List<String> options;
  final ValueChanged<String> onChanged;
  final bool allowAny;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    initialValue: options.contains(value)
        ? value
        : allowAny
        ? ''
        : null,
    decoration: InputDecoration(labelText: label),
    isExpanded: true,
    items: [
      if (allowAny) const DropdownMenuItem(value: '', child: Text('전체')),
      ...options.map(
        (item) => DropdownMenuItem(value: item, child: Text(item)),
      ),
    ],
    onChanged: (value) {
      if (value != null) onChanged(value);
    },
  );
}

class _Title extends StatelessWidget {
  const _Title({required this.text, this.description = ''});
  final String text;
  final String description;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        header: true,
        child: Text(
          text,
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.w700,
            letterSpacing: -.6,
          ),
        ),
      ),
      if (description.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            description,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              height: 1.5,
            ),
          ),
        ),
    ],
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.text, this.description = ''});
  final String text;
  final String description;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        header: true,
        child: Text(
          text,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            color: Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      if (description.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            description,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              height: 1.5,
            ),
          ),
        ),
    ],
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final border = theme.inputDecorationTheme.border;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: border is OutlineInputBorder
            ? border.borderRadius
            : BorderRadius.circular(10),
      ),
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    );
  }
}

class _AdLabel extends StatelessWidget {
  const _AdLabel();
  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: palette.secondaryContainer,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        '광고',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: palette.onSecondaryContainer,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Semantics(liveRegion: true, child: Text(message)),
    ),
  );
}

class _VerificationLabel extends StatelessWidget {
  const _VerificationLabel({required this.verification});
  final Map<String, dynamic> verification;
  @override
  Widget build(BuildContext context) {
    final leader = _value(verification['leader']);
    final year = _value(verification['year']);
    final verified = verification['status'] == 'verified' && leader.isNotEmpty;
    final rows = _rows(verification['rows']);
    final share = rows.where((r) => r['name'] == leader).firstOrNull?['share'];
    final color = verified
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).colorScheme.onSurfaceVariant;
    final text = verified
        ? [
            leader,
            if (share is num) '$share%',
            if (year.isNotEmpty) '· $year년 검증',
          ].join(' ')
        : year.isNotEmpty
        ? '$year년 매출 대조 · 주력분야 확인 중'
        : '주력분야 검증 전';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          verified ? Icons.verified_outlined : Icons.rule_outlined,
          size: 17,
          color: color,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13,
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _VerifiedRevenue extends StatelessWidget {
  const _VerifiedRevenue({required this.verification});
  final Map<String, dynamic> verification;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final rows = _rows(verification['rows']);
    final unclassified = (verification['unclassifiedShare'] as num?) ?? 0;
    final segments = [
      ...rows,
      if (unclassified > 0) {'name': '미분류·확인 중', 'share': unclassified},
    ];
    Color segmentColor(int index) => index >= rows.length
        ? colors.onSurfaceVariant.withValues(alpha: .22)
        : index == 0
        ? colors.primary
        : _chartColors[index % _chartColors.length];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionTitle(text: '분야별 매출'),
        const SizedBox(height: 8),
        _VerificationLabel(verification: verification),
        if (verification.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('RIFIT 검토가 완료되면 확인한 매출 비중을 공개합니다.'),
          ),
        if (segments.isNotEmpty) ...[
          const SizedBox(height: 14),
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: SizedBox(
                height: 11,
                child: Row(
                  children: [
                    for (final (i, row) in segments.indexed)
                      if ((row['share'] as num) > 0)
                        Expanded(
                          flex: ((row['share'] as num) * 100).round().clamp(
                            1,
                            10000,
                          ),
                          child: ColoredBox(
                            color: segmentColor(i),
                            child: const SizedBox.expand(),
                          ),
                        ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 7),
          for (final (i, row) in segments.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: segmentColor(i),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(child: Text(_value(row['name']))),
                  Text(
                    '${row['share']}%',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 6),
          Text(
            'RIFIT이 총매출과 계약·정산 증빙으로 대조한 비중입니다.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _FinanceReport extends StatelessWidget {
  const _FinanceReport({required this.data});
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final reviewed = DateTime.tryParse(_value(data['reviewedAt']));
    final reviewedDate = reviewed
        ?.toUtc()
        .add(const Duration(hours: 9))
        .toIso8601String()
        .substring(0, 10);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 5,
          children: [
            if (_value(data['year']).isNotEmpty) Text('${data['year']}년 기준'),
            Text('자료 기준일 ${_value(data['asOf'], '확인 필요')}'),
            Text('등급 ${_value(data['grade'], '확인 필요')}'),
            if (_value(data['source']).isNotEmpty) Text('출처 ${data['source']}'),
            if (reviewedDate != null) Text('검증일 $reviewedDate'),
          ],
        ),
        if (_value(data['summary']).isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Text(_value(data['summary'])),
          ),
        if (_rows(data['periods']).isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text('최근 3개년 자료 확인 필요'),
          )
        else
          _FinanceHistory(periods: _rows(data['periods'])),
        for (final row in _rows(data['indicators']))
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                children: [
                  Expanded(child: Text(_value(row['label']))),
                  Flexible(
                    child: Text(
                      '${_value(row['value'], '자료 없음')}${_value(row['unit'])}',
                      textAlign: TextAlign.end,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _Promotion extends StatelessWidget {
  const _Promotion({
    super.key,
    required this.workspace,
    required this.directory,
    required this.navigate,
  });

  final Workspace workspace;
  final Map<String, dynamic> directory;
  final void Function(String) navigate;

  @override
  Widget build(BuildContext context) {
    final profile = _map(directory['promotion']);
    final metrics = _map(directory['metrics']);
    final campaign = _map(directory['campaign']);
    final status = _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionTitle(
            text: '홍보 구독',
            description: workspace.promoPro
                ? '이용 중입니다. 공개 프로필은 광고 영역에 표시될 수 있습니다.'
                : '기본 프로필은 무료입니다. 홍보 구독을 신청하면 상단 광고에 참여할 수 있습니다.',
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              onPressed: () => navigate('promotionBilling'),
              child: const Text('홍보 구독 관리'),
            ),
          ),
          if (workspace.promoPro) ...[
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 14),
            _SectionTitle(
              text: '이번 달 반응',
              description: _value(metrics['month']),
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, bounds) {
                final data = [
                  ('광고 노출', metrics['impressions']),
                  ('광고 클릭', metrics['clicks']),
                  ('후보 저장', metrics['favorites']),
                ];
                final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
                final columns = (bounds.maxWidth / (70 * scale)).floor().clamp(
                  1,
                  3,
                );
                return Wrap(
                  spacing: 8,
                  runSpacing: 10,
                  children: [
                    for (final item in data)
                      SizedBox(
                        width: (bounds.maxWidth - (columns - 1) * 8) / columns,
                        child: _Metric(label: item.$1, value: item.$2),
                      ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
    final form = _ProfileEditor(
      key: ValueKey(workspace.promoPro),
      workspace: workspace,
      profile: profile,
      categories: _strings(directory['categories']),
      regions: _strings(directory['regions']),
    );
    final editor = _CampaignEditor(workspace: workspace, data: campaign);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Title(
          text: '내 업체 홍보',
          description: '공개 프로필과 대표 운영 사례를 관리하고, 검증된 주력 분야를 발주 기업에 소개하세요.',
        ),
        const SizedBox(height: 16),
        _VerificationLabel(
          verification: _map(profile['specialtyVerification']),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            onPressed: () => navigate('specialty'),
            icon: const Icon(Icons.verified_outlined),
            label: const Text('주력분야 검증 신청·내역'),
          ),
        ),
        const SizedBox(height: 20),
        const Divider(),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, bounds) {
            if (bounds.maxWidth < 730 ||
                MediaQuery.textScalerOf(context).scale(16) > 22) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  status,
                  const SizedBox(height: 22),
                  form,
                  if (workspace.promoPro) ...[
                    const SizedBox(height: 24),
                    editor,
                  ],
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 6, child: form),
                const SizedBox(width: 28),
                Expanded(
                  flex: 4,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      status,
                      if (workspace.promoPro) ...[
                        const SizedBox(height: 24),
                        editor,
                      ],
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});
  final String label;
  final Object? value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: Theme.of(context).textTheme.labelMedium),
      Text(
        _value(value, '—'),
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    ],
  );
}

class _EditorRow {
  _EditorRow(String first, String second)
    : primary = TextEditingController(text: first),
      secondary = TextEditingController(text: second);
  final TextEditingController primary;
  final TextEditingController secondary;

  void dispose() {
    primary.dispose();
    secondary.dispose();
  }
}

class _ProfileEditor extends StatefulWidget {
  const _ProfileEditor({
    super.key,
    required this.workspace,
    required this.profile,
    required this.categories,
    required this.regions,
  });

  final Workspace workspace;
  final Map<String, dynamic> profile;
  final List<String> categories;
  final List<String> regions;

  @override
  State<_ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<_ProfileEditor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _headline;
  late final TextEditingController _summary;
  late final List<_EditorRow> _cases;
  late String _category;
  late String _region;
  String? _notice;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    final profile = widget.profile;
    _headline = TextEditingController(text: _value(profile['headline']));
    _summary = TextEditingController(text: _value(profile['summary']));
    _category = _value(profile['category']);
    _region = _value(profile['region']);
    _cases = _rows(profile['cases'])
        .map(
          (item) =>
              _EditorRow(_value(item['title']), _value(item['description'])),
        )
        .toList();
  }

  @override
  void dispose() {
    _headline.dispose();
    _summary.dispose();
    for (final row in _cases) {
      row.dispose();
    }
    super.dispose();
  }

  void _remove(List<_EditorRow> rows, _EditorRow row) {
    setState(() => rows.remove(row));
    WidgetsBinding.instance.addPostFrameCallback((_) => row.dispose());
  }

  Future<void> _send({required bool publish}) async {
    if (_working || (publish && !_form.currentState!.validate())) return;
    setState(() {
      _working = true;
      _notice = null;
    });
    try {
      if (publish) {
        if (_category.isEmpty || _region.isEmpty) {
          throw const FormatException('업종과 운영 지역을 선택해 주세요.');
        }
        await widget.workspace.act('directory.saveProfile', {
          'category': _category,
          'region': _region,
          'headline': _headline.text,
          'summary': _summary.text,
          'specialties': const [],
          'cases': _cases
              .map(
                (row) => {
                  'title': row.primary.text,
                  'description': row.secondary.text,
                },
              )
              .toList(),
        });
      } else {
        await widget.workspace.act('directory.unpublish');
      }
      if (mounted) {
        setState(
          () => _notice = publish
              ? '운영업체 프로필을 공개했습니다.'
              : '운영업체 프로필을 비공개로 전환했습니다.',
        );
      }
    } catch (error) {
      if (mounted) setState(() => _notice = _error(error));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  String? _required(String? text) =>
      text == null || text.trim().isEmpty ? '내용을 입력해 주세요.' : null;

  @override
  Widget build(BuildContext context) {
    final published = widget.profile['status'] == 'published';
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(
            text: '운영 프로필',
            description: published ? '공개 중' : '비공개',
          ),
          const SizedBox(height: 13),
          LayoutBuilder(
            builder: (context, bounds) {
              final category = _Select(
                label: '업종',
                value: _category,
                options: widget.categories,
                onChanged: (value) => setState(() => _category = value),
                allowAny: false,
              );
              final region = _Select(
                label: '운영 지역',
                value: _region,
                options: widget.regions,
                onChanged: (value) => setState(() => _region = value),
                allowAny: false,
              );
              if (bounds.maxWidth <
                  225 * MediaQuery.textScalerOf(context).scale(14) / 14) {
                return Column(
                  children: [category, const SizedBox(height: 10), region],
                );
              }
              return Row(
                children: [
                  Expanded(child: category),
                  const SizedBox(width: 10),
                  Expanded(child: region),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _headline,
            decoration: const InputDecoration(labelText: '한 줄 소개'),
            maxLength: 100,
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _summary,
            decoration: const InputDecoration(labelText: '회사 소개'),
            validator: _required,
            maxLength: 600,
            maxLines: 4,
          ),
          const SizedBox(height: 16),
          _SectionTitle(
            text: '운영 사례',
            description: widget.workspace.promoPro
                ? '대표 사례와 홍보 구독 중 표시할 추가 사례를 등록하세요.'
                : '무료 프로필에는 대표 운영 사례 한 건을 공개할 수 있습니다.',
          ),
          const SizedBox(height: 8),
          for (final row in _cases)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                key: ObjectKey(row),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: row.primary,
                          decoration: const InputDecoration(labelText: '사례 제목'),
                          validator: _required,
                          maxLength: 80,
                        ),
                      ),
                      IconButton(
                        tooltip: '운영 사례 삭제',
                        onPressed: () => _remove(_cases, row),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  TextFormField(
                    controller: row.secondary,
                    decoration: const InputDecoration(labelText: '사례 설명'),
                    validator: _required,
                    maxLength: 400,
                    maxLines: 3,
                  ),
                ],
              ),
            ),
          TextButton.icon(
            onPressed: _cases.length >= (widget.workspace.promoPro ? 6 : 1)
                ? null
                : () => setState(() => _cases.add(_EditorRow('', ''))),
            icon: const Icon(Icons.add_rounded),
            label: const Text('사례 추가'),
          ),
          if (_notice != null) ...[
            const SizedBox(height: 9),
            _Notice(message: _notice!),
          ],
          const SizedBox(height: 15),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton(
                onPressed: _working ? null : () => _send(publish: true),
                child: Text(_working ? '저장 중' : '프로필 공개 저장'),
              ),
              if (published)
                OutlinedButton(
                  onPressed: _working ? null : () => _send(publish: false),
                  child: const Text('프로필 비공개'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

const _financeMeasures = [
  (key: 'revenueMillionKrw', title: '매출', unit: '백만 원'),
  (key: 'operatingProfitMillionKrw', title: '영업이익', unit: '백만 원'),
  (key: 'cashLiquidityRatio', title: '현금유동비율', unit: '%'),
];

class _FinanceHistory extends StatelessWidget {
  const _FinanceHistory({required this.periods});
  final List<Map<String, dynamic>> periods;

  String _amount(Object? value) => value is num
      ? value == value.roundToDouble()
            ? value.toStringAsFixed(0)
            : value.toStringAsFixed(1)
      : '확인 필요';

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 15),
      for (final measure in _financeMeasures) ...[
        Text(
          '${measure.title} · ${measure.unit}',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 5),
        _chart(context, measure.key),
        const SizedBox(height: 14),
      ],
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text('최근 3개년 수치 표'),
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              horizontalMargin: 10,
              columnSpacing: 17,
              columns: [
                const DataColumn(label: Text('연도')),
                for (final measure in _financeMeasures)
                  DataColumn(
                    label: Text('${measure.title}\n${measure.unit}'),
                    numeric: true,
                  ),
              ],
              rows: [
                for (final period in periods)
                  DataRow(
                    cells: [
                      DataCell(Text(_value(period['year'], '확인 필요'))),
                      for (final measure in _financeMeasures)
                        DataCell(Text(_amount(period[measure.key]))),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    ],
  );

  Widget _chart(BuildContext context, String field) {
    final values = periods.map((period) => period[field]).whereType<num>();
    final maximum = values.fold<num>(
      0,
      (max, current) => current.abs() > max ? current.abs() : max,
    );
    return Column(
      children: [
        for (final period in periods)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                SizedBox(width: 46, child: Text(_value(period['year']))),
                Expanded(
                  child: period[field] is num
                      ? ExcludeSemantics(
                          child: LinearProgressIndicator(
                            value: maximum == 0
                                ? 0
                                : (period[field] as num).abs() / maximum,
                            color: (period[field] as num) < 0
                                ? Theme.of(context).colorScheme.error
                                : Theme.of(context).colorScheme.primary,
                            backgroundColor: Theme.of(
                              context,
                            ).colorScheme.outlineVariant,
                            minHeight: 6,
                            borderRadius: BorderRadius.circular(5),
                          ),
                        )
                      : const SizedBox(height: 6),
                ),
                const SizedBox(width: 9),
                SizedBox(
                  width: 80,
                  child: Text(
                    _amount(period[field]),
                    textAlign: TextAlign.end,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CampaignEditor extends StatefulWidget {
  const _CampaignEditor({required this.workspace, required this.data});
  final Workspace workspace;
  final Map<String, dynamic> data;

  @override
  State<_CampaignEditor> createState() => _CampaignEditorState();
}

class _CampaignEditorState extends State<_CampaignEditor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _body;
  bool _saving = false;
  String? _status;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: _value(widget.data['title']));
    _body = TextEditingController(text: _value(widget.data['body']));
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? '내용을 입력해 주세요.' : null;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _status = null;
    });
    try {
      await widget.workspace.act('directory.savePromotion', {
        'title': _title.text,
        'body': _body.text,
      });
      if (mounted) setState(() => _status = '광고 소개를 저장했습니다.');
    } catch (error) {
      if (mounted) setState(() => _status = _error(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionTitle(
          text: '광고 소개',
          description: '홍보 구독이 활성인 동안 광고 구역과 공개 프로필에 표시됩니다.',
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: _title,
          validator: _required,
          maxLength: 80,
          decoration: const InputDecoration(labelText: '광고 제목'),
        ),
        const SizedBox(height: 5),
        TextFormField(
          controller: _body,
          validator: _required,
          maxLength: 480,
          maxLines: 3,
          decoration: const InputDecoration(labelText: '광고 소개'),
        ),
        if (_status != null) _Notice(message: _status!),
        const SizedBox(height: 7),
        OutlinedButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? '저장 중' : '광고 소개 저장'),
        ),
      ],
    ),
  );
}
