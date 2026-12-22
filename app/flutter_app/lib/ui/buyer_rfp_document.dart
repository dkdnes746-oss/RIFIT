import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../data/buyer_rfp_record.dart';
import 'app.dart' show Panel;
import 'buyer_rfp_browser.dart';
import 'workspace_scroll_region.dart';

class BuyerRfpDocument extends StatefulWidget {
  const BuyerRfpDocument({
    super.key,
    required this.file,
    required this.read,
    this.embedded = false,
    this.registrationPaper,
  });
  final RfpFile file;
  final Future<Uint8List> Function() read;
  final bool embedded;
  final BoxDecoration? registrationPaper;

  @override
  State<BuyerRfpDocument> createState() => _BuyerRfpDocumentState();
}

class _BuyerRfpDocumentState extends State<BuyerRfpDocument> {
  final _documentScroll = ScrollController(keepScrollOffset: false);
  final _renderedDocument = GlobalKey();
  double _loadingHeight = 240;
  late Future<Uint8List> _bytes = widget.read();
  int _page = 1;
  int _sheet = 0;
  late Future<Map<String, dynamic>> _content = _render();
  bool _downloading = false;

  @override
  void dispose() {
    _documentScroll.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _render() async {
    final bytes = await _bytes;
    return renderRfpFile(bytes, widget.file.format, _page, _sheet);
  }

  void _navigate({int? page, int? sheet}) {
    _loadingHeight = _renderedDocument.currentContext?.size?.height ?? 240;
    if (_documentScroll.hasClients) _documentScroll.jumpTo(0);
    setState(() {
      if (page != null) _page = page;
      if (sheet != null) _sheet = sheet;
      _content = _render();
    });
  }

  Future<void> _download() async {
    setState(() => _downloading = true);
    try {
      final file = widget.file;
      final bytes = await _bytes;
      if (mounted) downloadRfpFile(file.name, file.format.mime, bytes);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('저장된 원본 파일을 가져오지 못했습니다.')));
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final format = widget.file.format;
    final registration = widget.registrationPaper != null;
    final filename = Text(
      widget.file.name,
      softWrap: true,
      style: TextStyle(
        color: theme.colorScheme.onSurfaceVariant,
        fontSize: registration ? 13 : null,
        fontWeight: registration ? FontWeight.w600 : null,
      ),
    );
    final download = TextButton.icon(
      onPressed: _downloading ? null : _download,
      icon: const Icon(Icons.download_outlined, size: 18),
      label: Text(_downloading ? '원본 가져오는 중' : '원본 다운로드'),
    );
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!registration) ...[
          Semantics(
            header: true,
            child: Text(
              '문서 미리보기',
              style: theme.textTheme.titleLarge?.copyWith(
                color: const Color(0xFF17365D),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 5),
        ],
        if (registration)
          LayoutBuilder(
            builder: (context, size) => size.maxWidth >= 420
                ? Row(
                    children: [
                      Expanded(child: filename),
                      const SizedBox(width: 8),
                      download,
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [filename, download],
                  ),
          )
        else ...[
          filename,
          Align(alignment: Alignment.centerLeft, child: download),
        ],
        if (format != RfpFormat.pdf)
          Text(
            format == RfpFormat.docx
                ? 'Word 미리보기는 원본과 줄바꿈·페이지 배치가 다를 수 있습니다.'
                : '시트의 값을 표시합니다. 셀 서식과 병합은 원본에서 확인하세요.',
            style: registration ? theme.textTheme.bodySmall : null,
          ),
        const SizedBox(height: 10),
        FutureBuilder<Map<String, dynamic>>(
          future: _content,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return SizedBox(
                height: _loadingHeight,
                child: const Center(
                  child: CircularProgressIndicator(
                    semanticsLabel: '문서 내용을 불러오는 중',
                  ),
                ),
              );
            }
            if (snapshot.hasError || !snapshot.hasData) {
              return DecoratedBox(
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '미리보기를 열 수 없습니다. 손상되었거나 암호로 보호된 파일일 수 있습니다. 원본 다운로드로 파일을 확인하세요.',
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          _bytes = widget.read();
                          _content = _render();
                        }),
                        child: const Text('다시 불러오기'),
                      ),
                    ],
                  ),
                ),
              );
            }
            return KeyedSubtree(
              key: _renderedDocument,
              child: _document(snapshot.data!),
            );
          },
        ),
      ],
    );
    return widget.embedded
        ? Padding(
            padding: registration
                ? const EdgeInsets.fromLTRB(16, 8, 16, 16)
                : const EdgeInsets.all(20),
            child: content,
          )
        : Panel(child: content);
  }

  Widget _document(Map<String, dynamic> data) {
    switch (widget.file.format) {
      case RfpFormat.pdf:
        final pages = data['pages'] as int;
        final width = data['width'] as num?;
        final height = data['height'] as num?;
        final image = Image.memory(
          base64Decode(data['png'] as String),
          width: double.infinity,
          fit: BoxFit.fitWidth,
          semanticLabel: '${widget.file.name}의 $_page쪽',
        );
        return Column(
          children: [
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                IconButton(
                  tooltip: '이전 PDF 페이지',
                  onPressed: _page > 1
                      ? () => _navigate(page: _page - 1)
                      : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Text('PDF $_page / $pages쪽'),
                IconButton(
                  tooltip: '다음 PDF 페이지',
                  onPressed: _page < pages
                      ? () => _navigate(page: _page + 1)
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            _paper(
              width != null && height != null && width > 0 && height > 0
                  ? AspectRatio(aspectRatio: width / height, child: image)
                  : image,
            ),
          ],
        );
      case RfpFormat.docx:
        return _paper(
          SelectionArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final block in data['blocks'] as List)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: block['rows'] is List
                        ? _table(block['rows'] as List)
                        : Text(
                            block['text'] as String,
                            style: block['heading'] == true
                                ? Theme.of(context).textTheme.titleMedium
                                : null,
                          ),
                  ),
                if (data['limited'] == true)
                  const Text('문서의 일부를 표시했습니다. 전체 내용은 원본에서 확인하세요.'),
              ],
            ),
          ),
        );
      case RfpFormat.xlsx:
        final sheets = (data['sheets'] as List).cast<String>();
        final rows = data['rows'] as List;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<int>(
              key: ValueKey(_sheet),
              initialValue: _sheet,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Excel 시트',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final (index, sheet) in sheets.indexed)
                  DropdownMenuItem(
                    value: index,
                    child: Text(sheet, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (index) {
                if (index != null) _navigate(sheet: index);
              },
            ),
            const SizedBox(height: 12),
            _paper(
              SelectionArea(
                child: rows.isEmpty
                    ? const Text('이 시트에 표시할 셀이 없습니다.')
                    : _table(rows),
              ),
            ),
            if (data['limited'] == true) ...[
              const SizedBox(height: 6),
              const Text('미리보기는 시트의 최대 100개 행과 24개 열을 표시합니다.'),
            ],
          ],
        );
    }
  }

  Widget _paper(Widget child) => Container(
    constraints: BoxConstraints(
      maxHeight: (MediaQuery.sizeOf(context).height * .58).clamp(180.0, 455.0),
    ),
    width: double.infinity,
    padding: EdgeInsets.all(widget.registrationPaper == null ? 12 : 16),
    decoration:
        widget.registrationPaper ??
        BoxDecoration(
          color: const Color(0xFFF7F9FD),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFDCE6F3)),
        ),
    child: WorkspaceScrollRegion(
      controller: _documentScroll,
      child: Scrollbar(
        controller: _documentScroll,
        interactive: true,
        child: SingleChildScrollView(
          controller: _documentScroll,
          primary: false,
          child: child,
        ),
      ),
    ),
  );

  Widget _table(List<dynamic> rows) {
    final count = rows.fold<int>(
      0,
      (count, row) => (row as List).length > count ? row.length : count,
    );
    if (count == 0) return const SizedBox.shrink();
    return SingleChildScrollView(
      primary: false,
      scrollDirection: Axis.horizontal,
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        border: TableBorder.all(color: const Color(0xFFDCE6F3)),
        children: [
          for (final row in rows.cast<List>())
            TableRow(
              children: [
                for (var index = 0; index < count; index++)
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 60,
                      maxWidth: 260,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      child: Text(
                        index < row.length ? row[index].toString() : '',
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
