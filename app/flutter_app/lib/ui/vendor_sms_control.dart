import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/vendor_bids.dart';
import '../data/vendor_sms.dart';
import 'app.dart' show Panel, StatusLabel;
import 'preferences.dart';
import 'workspace_controller.dart';

class VendorSmsControl extends StatefulWidget {
  const VendorSmsControl({
    super.key,
    required this.model,
    required this.scope,
    this.samplePrivateAccess,
  });

  final WorkspaceController model;
  final (String, String) scope;
  final bool? samplePrivateAccess;

  @override
  State<VendorSmsControl> createState() => _VendorSmsControlState();
}

class _VendorSmsControlState extends State<VendorSmsControl> {
  VendorSmsSettings? _saved;
  bool? _privateAccess;
  bool _storageUnavailable = false;

  String get _key => vendorSmsPreviewKey(widget.scope);
  bool get _current => mounted && widget.model.vendorSmsScope == widget.scope;

  @override
  void initState() {
    super.initState();
    _load();
    if (_saved?.targets.contains(BidKind.private) == true) _refreshAccess();
  }

  @override
  void didUpdateWidget(covariant VendorSmsControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.samplePrivateAccess != oldWidget.samplePrivateAccess) {
      _privateAccess = widget.samplePrivateAccess;
    }
  }

  void _load() {
    try {
      _saved = VendorSmsSettings.decode(readVendorSmsPreview(_key));
      _storageUnavailable = false;
    } catch (_) {
      _storageUnavailable = true;
    }
    _privateAccess = widget.samplePrivateAccess;
  }

  Future<bool?> _refreshAccess() async {
    bool? allowed;
    try {
      allowed = await widget.model.repository.vendorBidPrivateAccess();
    } catch (_) {
      allowed = null;
    }
    if (_current && _privateAccess != allowed) {
      setState(() => _privateAccess = allowed);
    }
    return allowed;
  }

  Future<void> _open() async {
    if (_storageUnavailable) {
      setState(_load);
      if (_storageUnavailable) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('브라우저 저장 공간에 접근할 수 없습니다.')),
        );
        return;
      }
    }
    final result = await showDialog<VendorSmsSettings>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _VendorSmsDialog(
        saved: _saved,
        readPrivateAccess: _refreshAccess,
        subscriptionLimitsApplied: widget.model.subscriptionLimitsApplied,
        save: (settings) {
          if (!_current) {
            throw const WorkspaceException('계정이 변경되었습니다. 설정을 다시 열어 주세요.');
          }
          writeVendorSmsPreview(_key, settings.encode());
        },
      ),
    );
    if (!_current || result == null) return;
    setState(() => _saved = result);
  }

  @override
  Widget build(BuildContext context) {
    final active =
        _saved
            ?.allowedTargets(privateAccess: _privateAccess == true)
            .isNotEmpty ??
        false;
    final status = _storageUnavailable
        ? '확인 불가'
        : _saved == null
        ? '미설정'
        : active
        ? '설정됨'
        : '수신 꺼짐';
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      child: Panel(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Icon(
              Icons.notifications_none_rounded,
              color: theme.colorScheme.primary,
              size: 19,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '문자 알림',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '체험용 · 문자 미연동',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Semantics(
              container: true,
              liveRegion: true,
              label: '문자 알림 상태 $status',
              excludeSemantics: true,
              child: StatusLabel(status, accent: active),
            ),
            const SizedBox(width: 7),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 44),
                visualDensity: VisualDensity.standard,
              ),
              onPressed: _open,
              child: Text(_saved == null ? '문자 알림 설정' : '설정 변경'),
            ),
          ],
        ),
      ),
    );
  }
}

class _VendorSmsDialog extends StatefulWidget {
  const _VendorSmsDialog({
    required this.saved,
    required this.readPrivateAccess,
    required this.subscriptionLimitsApplied,
    required this.save,
  });

  final VendorSmsSettings? saved;
  final Future<bool?> Function() readPrivateAccess;
  final bool subscriptionLimitsApplied;
  final ValueChanged<VendorSmsSettings> save;

  @override
  State<_VendorSmsDialog> createState() => _VendorSmsDialogState();
}

class _VendorSmsDialogState extends State<_VendorSmsDialog> {
  late VendorSmsSampleNumber _sample;
  late final Set<String> _fields;
  late final Set<BidKind> _targets;
  VendorSmsSampleNumber? _number;
  bool _consent = false;
  bool? _privateAccess;
  bool _checking = true;
  bool _saving = false;
  String? _problem;

  @override
  void initState() {
    super.initState();
    final saved = widget.saved;
    _number = saved?.number;
    _sample = saved?.number ?? VendorSmsSampleNumber.first;
    _fields = {...?saved?.fields};
    _targets = {...?saved?.targets};
    _consent = saved?.enabled == true;
    _loadAccess();
  }

  Future<void> _loadAccess() async {
    final allowed = await widget.readPrivateAccess();
    if (!mounted) return;
    setState(() {
      _privateAccess = allowed;
      _checking = false;
      if (allowed != true) _targets.remove(BidKind.private);
    });
  }

  bool get _ready =>
      _number != null && _fields.isNotEmpty && _targets.isNotEmpty && _consent;

  Future<void> _commit({bool disable = false}) async {
    final saved = widget.saved;
    if (_saving || (disable ? saved == null : !_ready)) return;
    setState(() {
      _saving = true;
      _problem = null;
    });
    try {
      if (!disable && _targets.contains(BidKind.private)) {
        final allowed = await widget.readPrivateAccess();
        if (!mounted) return;
        if (allowed != true) {
          setState(() {
            _privateAccess = allowed;
            _targets.remove(BidKind.private);
            _problem = '민간 공고 구독을 확인할 수 없습니다. 수신 대상을 다시 선택해 주세요.';
          });
          return;
        }
      }

      final next = disable
          ? saved!.disable()
          : VendorSmsSettings(
              number: _number!,
              enabled: true,
              fields: Set.unmodifiable(_fields),
              targets: Set.unmodifiable(_targets),
            );
      widget.save(next);
      if (mounted) Navigator.of(context).pop(next);
    } catch (error) {
      if (mounted) {
        setState(
          () => _problem = error is WorkspaceException
              ? error.message
              : '설정을 저장하지 못했습니다. 기존 설정은 유지됩니다. 다시 시도해 주세요.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final confirmed = _number;
    final editable = confirmed != null && !_saving;
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        title: const Text('문자 알림 설정'),
        content: SizedBox(
          width: 460,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const StatusLabel('체험용 · 문자 미연동'),
              const SizedBox(height: 8),
              const Text('샘플 번호로 확인과 저장을 체험합니다. 설정은 이 브라우저의 현재 계정에 저장됩니다.'),
              const SizedBox(height: 20),
              Text('1. 수신번호 확인', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              if (confirmed != null)
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(confirmed.masked, style: theme.textTheme.titleSmall),
                    const StatusLabel('확인됨', accent: true),
                    TextButton(
                      onPressed: _saving
                          ? null
                          : () => setState(() {
                              _sample = confirmed == VendorSmsSampleNumber.first
                                  ? VendorSmsSampleNumber.second
                                  : VendorSmsSampleNumber.first;
                              _number = null;
                              _consent = false;
                            }),
                      child: const Text('번호 변경'),
                    ),
                  ],
                )
              else ...[
                DropdownButtonFormField<VendorSmsSampleNumber>(
                  initialValue: _sample,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: '체험 수신번호'),
                  onChanged: _saving
                      ? null
                      : (number) {
                          if (number != null) setState(() => _sample = number);
                        },
                  items: [
                    for (final number in VendorSmsSampleNumber.values)
                      DropdownMenuItem(
                        value: number,
                        child: Text('${number.label} · ${number.masked}'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _saving
                      ? null
                      : () => setState(() => _number = _sample),
                  child: const Text('샘플 번호 확인'),
                ),
              ],
              const SizedBox(height: 18),
              const Divider(),
              const SizedBox(height: 9),
              Text('2. 관심 분야와 수신 대상', style: theme.textTheme.titleMedium),
              if (confirmed == null)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('수신번호를 확인한 뒤 선택할 수 있습니다.'),
                ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 3,
                children: [
                  for (final field in vendorBidFields)
                    FilterChip(
                      label: Text(field),
                      selected: _fields.contains(field),
                      onSelected: editable
                          ? (value) => setState(() {
                              if (value) {
                                _fields.add(field);
                              } else {
                                _fields.remove(field);
                              }
                            })
                          : null,
                    ),
                ],
              ),
              const SizedBox(height: 6),
              CheckboxListTile(
                title: const Text('공공 신규 공고'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _targets.contains(BidKind.public),
                onChanged: editable
                    ? (value) => _setTarget(BidKind.public, value)
                    : null,
              ),
              CheckboxListTile(
                title: const Text('민간 신규 공고'),
                subtitle: _checking
                    ? Text(
                        widget.subscriptionLimitsApplied
                            ? '구독 확인 중'
                            : '열람 권한 확인 중',
                      )
                    : _privateAccess == true
                    ? null
                    : Text(
                        widget.subscriptionLimitsApplied
                            ? (_privateAccess == null
                                  ? '구독 전용 · 구독 확인 불가'
                                  : '구독 전용')
                            : '민간 공고 열람 권한을 확인해 주세요.',
                      ),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _targets.contains(BidKind.private),
                onChanged: editable && !_checking && _privateAccess == true
                    ? (value) => _setTarget(BidKind.private, value)
                    : null,
              ),
              const Divider(),
              const SizedBox(height: 7),
              Text('3. 수신 동의 및 저장', style: theme.textTheme.titleMedium),
              CheckboxListTile(
                title: const Text('선택한 관심 분야의 신규 공고 문자 수신에 동의합니다.'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _consent,
                onChanged: editable
                    ? (value) => setState(() => _consent = value == true)
                    : null,
              ),
              if (_problem case final message?)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    message,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          if (widget.saved?.enabled == true)
            TextButton(
              onPressed: _saving ? null : () => _commit(disable: true),
              child: const Text('문자 끄기'),
            ),
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: _ready && !_saving ? () => _commit() : null,
            child: Text(_saving ? '저장 중' : '설정 저장'),
          ),
        ],
      ),
    );
  }

  void _setTarget(BidKind kind, bool? checked) => setState(() {
    if (checked == true) {
      _targets.add(kind);
    } else {
      _targets.remove(kind);
    }
    _consent = false;
  });
}
