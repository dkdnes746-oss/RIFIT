import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../company_summary/buyer_company_catalog.dart' show RevenueField;
import '../data/buyer_showroom.dart';
import '../data/models.dart';
import '../data/showroom_profile.dart';
import 'app.dart' show Panel;
import 'buyer_showroom_view.dart';

class VendorShowroomProfile extends StatefulWidget {
  const VendorShowroomProfile({
    super.key,
    required this.store,
    required this.canEdit,
  });

  final ShowroomProfileStore store;
  final bool canEdit;

  @override
  State<VendorShowroomProfile> createState() => _VendorShowroomProfileState();
}

class _VendorShowroomProfileState extends State<VendorShowroomProfile> {
  final _form = GlobalKey<FormState>();
  final _summary = TextEditingController();
  final _slides =
      <({TextEditingController title, TextEditingController body})>[];
  BuyerPromotion? _draft;
  String? _published;
  RevenueField? _field;
  bool _videoMode = false;
  bool _dirty = false;
  bool _busy = false;
  bool _loaded = false;
  String? _message;
  Uint8List? _video;
  String? _videoName;
  String? _captions;
  String? _captionsName;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _summary.dispose();
    for (final slide in _slides) {
      slide.title.dispose();
      slide.body.dispose();
    }
    super.dispose();
  }

  void _append([IntroductionSlide? slide]) => _slides.add((
    title: TextEditingController(text: slide?.title),
    body: TextEditingController(text: slide?.body),
  ));

  void _changed() {
    if (!_dirty) setState(() => _dirty = true);
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } on WorkspaceException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (_) {
      if (mounted) setState(() => _message = '홍보 준비 중 문제가 발생했습니다. 다시 시도하세요.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() => _run(() async {
    final profile = await widget.store.supplier({'action': 'read'});
    if (!mounted) return;
    final draft = profile.draft;
    setState(() {
      _draft = draft;
      _published = profile.publishedRevision;
      _summary.text = draft?.serviceSummary ?? '';
      _field = draft?.field;
      _videoMode = draft?.hasVideo ?? false;
      for (final slide in draft?.slides ?? const <IntroductionSlide>[]) {
        _append(slide);
      }
      if (_slides.isEmpty) _append();
      _loaded = true;
    });
  });

  Future<void> _select({required bool video}) => _run(() async {
    final extension = video ? 'mp4' : 'vtt';
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: [extension],
    );
    if (!mounted || files.isEmpty) return;
    final file = files.first;
    final limit = video ? 6 * 1024 * 1024 : 32 * 1024;
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in file.readAsByteStream()) {
      if (bytes.length + chunk.length > limit) {
        throw WorkspaceException(
          video ? 'MP4는 6MB까지 첨부할 수 있습니다.' : 'WebVTT는 32KB까지 첨부할 수 있습니다.',
        );
      }
      bytes.add(chunk);
    }
    if (bytes.isEmpty) throw const WorkspaceException('빈 파일은 첨부할 수 없습니다.');
    final content = bytes.takeBytes();
    if (!mounted) return;
    setState(() {
      if (video) {
        _video = content;
        _videoName = file.name;
      } else {
        _captions = utf8.decode(content);
        _captionsName = file.name;
      }
      _dirty = true;
    });
  });

  Future<void> _save() async {
    if (_form.currentState?.validate() != true) return;
    if (_videoMode &&
        ((_video == null) != (_captions == null) ||
            (_video == null && _draft?.hasVideo != true))) {
      setState(() => _message = 'MP4 영상과 한글 자막 파일을 함께 선택하세요.');
      return;
    }
    await _run(() async {
      final updated = await widget.store.supplier({
        'action': 'save',
        'revision': _draft?.publishedRevision,
        'field': _field!.name,
        'summary': _summary.text,
        'kind': _videoMode ? 'video' : 'slides',
        if (_videoMode && _video != null) 'video': base64Encode(_video!),
        if (_videoMode && _captions != null) 'captions': _captions!,
        if (!_videoMode)
          'slides': [
            for (final slide in _slides)
              {'title': slide.title.text, 'body': slide.body.text},
          ],
      });
      if (!mounted) return;
      setState(() {
        _draft = updated.draft;
        _published = updated.publishedRevision;
        _video = null;
        _videoName = null;
        _captions = null;
        _captionsName = null;
        _dirty = false;
        _message = 'Company Profile을 저장하고 비공개 홍보 초안을 준비했습니다.';
      });
    });
  }

  Future<void> _preview(BuyerPromotion draft) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('홍보관 공개 미리보기'),
        content: SizedBox(
          width: 650,
          child: SingleChildScrollView(
            child: BuyerPromotionCard(
              promotion: draft,
              onMedia: () => showIntroduction(
                context,
                draft,
                store: widget.store,
                draft: true,
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('닫기'),
          ),
          if (widget.canEdit)
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('홍보관에 게시'),
            ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _changePublication('publish', draft.publishedRevision!);
    }
  }

  Future<void> _changePublication(String action, String revision) =>
      _run(() async {
        final profile = await widget.store.supplier({
          'action': action,
          'revision': revision,
          if (action == 'publish') 'confirmed': true,
        });
        if (mounted) {
          setState(() {
            _published = profile.publishedRevision;
            _message = action == 'publish' ? '홍보관에 게시했습니다.' : '홍보관 게시를 취소했습니다.';
          });
        }
      });

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    final editable = widget.canEdit && !_busy;
    const fieldRequired = '이 항목을 작성해 주세요.';
    String? requiredValue(String? value) =>
        (value?.trim().length ?? 0) < 2 ? fieldRequired : null;
    return Panel(
      child: Form(
        key: _form,
        onChanged: _changed,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('기업 홍보관', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              _published == null
                  ? '미게시 · 초안은 소속 기업만 열람합니다.'
                  : _published == draft?.publishedRevision
                  ? '홍보관 게시 중'
                  : '홍보관 게시 중 · 수정본은 비공개 초안입니다.',
            ),
            if (_busy) const LinearProgressIndicator(),
            if (_message case final message?) ...[
              const SizedBox(height: 8),
              Semantics(liveRegion: true, child: Text(message)),
            ],
            if (!_loaded && !_busy)
              TextButton(onPressed: _load, child: const Text('다시 불러오기')),
            if (_loaded && widget.canEdit) ...[
              const SizedBox(height: 14),
              DropdownButtonFormField<RevenueField>(
                initialValue: _field,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '공개 업무 분야'),
                items: [
                  for (final field in showroomFields.entries)
                    DropdownMenuItem(
                      value: field.key,
                      child: Text(field.value),
                    ),
                ],
                onChanged: editable
                    ? (value) => setState(() {
                        _field = value;
                        _dirty = true;
                      })
                    : null,
                validator: (value) => value == null ? '업무 분야를 선택하세요.' : null,
              ),
              TextFormField(
                controller: _summary,
                enabled: editable,
                maxLength: 240,
                decoration: const InputDecoration(labelText: '공개 기업 소개'),
                validator: requiredValue,
              ),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('소개 슬라이드'),
                    selected: !_videoMode,
                    onSelected: editable
                        ? (_) => setState(() {
                            _videoMode = false;
                            _dirty = true;
                          })
                        : null,
                  ),
                  ChoiceChip(
                    label: const Text('영상 1개'),
                    selected: _videoMode,
                    onSelected: editable
                        ? (_) => setState(() {
                            _videoMode = true;
                            _dirty = true;
                          })
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_videoMode) ...[
                Text(
                  _videoName ??
                      (draft?.hasVideo == true ? '저장한 MP4 영상' : 'MP4 · 최대 6MB'),
                ),
                TextButton(
                  onPressed: editable ? () => _select(video: true) : null,
                  child: const Text('MP4 영상 선택'),
                ),
                Text(
                  _captionsName ??
                      (draft?.hasVideo == true
                          ? '저장한 한글 자막'
                          : '한글 자막 · WebVTT'),
                ),
                TextButton(
                  onPressed: editable ? () => _select(video: false) : null,
                  child: const Text('자막 선택'),
                ),
              ] else ...[
                for (final (index, slide) in _slides.indexed) ...[
                  Text('슬라이드 ${index + 1}'),
                  TextFormField(
                    controller: slide.title,
                    enabled: editable,
                    maxLength: 70,
                    decoration: const InputDecoration(labelText: '제목'),
                    validator: requiredValue,
                  ),
                  TextFormField(
                    controller: slide.body,
                    enabled: editable,
                    maxLength: 300,
                    decoration: const InputDecoration(labelText: '내용'),
                    validator: requiredValue,
                  ),
                ],
                Wrap(
                  spacing: 4,
                  children: [
                    TextButton(
                      onPressed: editable && _slides.length < 5
                          ? () => setState(() {
                              _append();
                              _dirty = true;
                            })
                          : null,
                      child: const Text('슬라이드 추가'),
                    ),
                    TextButton(
                      onPressed: editable && _slides.length > 1
                          ? () {
                              final removed = _slides.last;
                              setState(() {
                                _slides.removeLast();
                                _dirty = true;
                              });
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                removed.title.dispose();
                                removed.body.dispose();
                              });
                            }
                          : null,
                      child: const Text('마지막 슬라이드 제거'),
                    ),
                  ],
                ),
              ],
            ],
            if (_loaded && !widget.canEdit)
              const Text('회사 관리자가 프로필을 편집하고 게시할 수 있습니다.'),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (_loaded && widget.canEdit)
                  FilledButton(
                    onPressed: editable ? _save : null,
                    child: const Text('프로필 완료 · 초안 저장'),
                  ),
                if (draft != null)
                  OutlinedButton(
                    onPressed: !_busy && !_dirty ? () => _preview(draft) : null,
                    child: const Text('공개 미리보기'),
                  ),
                if (_published case final revision? when widget.canEdit)
                  TextButton(
                    onPressed: editable
                        ? () => _changePublication('withdraw', revision)
                        : null,
                    child: const Text('게시 취소'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
