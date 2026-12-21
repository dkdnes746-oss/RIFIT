import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../company_summary/buyer_assistant.dart';
import '../company_summary/dashboard.dart';
import '../onboarding/components.dart' show blue, navy;
import 'workspace_scroll_region.dart';

const _questionHint = '리핏 이용 방법이나 업체에 대해 물어보세요';

class BuyerAssistantChat extends StatefulWidget {
  const BuyerAssistantChat({
    super.key,
    required this.session,
    required this.comparison,
    required this.menus,
    required this.onClose,
    required this.onNavigate,
    this.modal = false,
  });

  final BuyerAssistantSession session;
  final AssistantComparison? comparison;
  final AssistantMenus menus;
  final VoidCallback onClose;
  final ValueChanged<String> onNavigate;
  final bool modal;

  @override
  State<BuyerAssistantChat> createState() => _BuyerAssistantChatState();
}

class _BuyerAssistantChatState extends State<BuyerAssistantChat> {
  late final TextEditingController _draft;
  final _history = ScrollController();
  final _input = FocusNode();
  final _closeFocus = FocusNode();

  static bool _canSend(TextEditingValue draft) =>
      draft.text.trim().isNotEmpty &&
      (!draft.composing.isValid || draft.composing.isCollapsed);

  @override
  void initState() {
    super.initState();
    final text = widget.session.draft;
    _draft = TextEditingController.fromValue(
      TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      ),
    )..addListener(_saveDraft);
    _scrollToLatest();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _closeFocus.requestFocus();
    });
  }

  void _saveDraft() => widget.session.draft = _draft.text;

  @override
  void dispose() {
    _draft.dispose();
    _history.dispose();
    _input.dispose();
    _closeFocus.dispose();
    super.dispose();
  }

  void _scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _history.hasClients) {
        _history.jumpTo(_history.position.maxScrollExtent);
      }
    });
  }

  void _send({String? example}) {
    if (example == null && !_canSend(_draft.value)) return;
    setState(() {
      widget.session.send(
        example ?? _draft.text,
        menus: widget.menus,
        current: widget.comparison,
      );
      if (example == null) _draft.clear();
    });
    if (example == null) _input.unfocus();
    _scrollToLatest();
  }

  @override
  Widget build(BuildContext context) {
    final messages = widget.session.messages;
    final comparison = widget.comparison;
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.apply(
          fontFamily: 'Pretendard',
          fontFamilyFallback: const ['NotoSansKR'],
        ),
      ),
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): widget.onClose,
        },
        child: Material(
          key: const ValueKey('buyer-assistant-chat'),
          color: Colors.white,
          child: WorkspaceScrollRegion(
            controller: _history,
            focusOnPointer: false,
            trapFocus: widget.modal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ColoredBox(
                  color: navy,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 10, 10, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(
                                header: true,
                                child: const Text(
                                  buyerAssistantTitle,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                '체험용 · AI 미연동',
                                style: TextStyle(color: Color(0xFFE0ECFF)),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          key: const ValueKey('buyer-assistant-close'),
                          focusNode: _closeFocus,
                          tooltip: '도우미 닫기',
                          color: Colors.white,
                          onPressed: widget.onClose,
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                ),
                if (comparison != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    color: const Color(0xFFF4F7FB),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        comparison.companies.isEmpty
                            ? '현재 비교 중인 업체가 없습니다.'
                            : '현재 비교 중: ${comparison.companies.map((company) => company.name).join(' · ')}\n${comparison.field.label}',
                        style: const TextStyle(
                          color: navy,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: ListView(
                    controller: _history,
                    primary: false,
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (messages.isEmpty) ...[
                        const Text(
                          '리핏 메뉴를 찾거나, 현재 비교표에서 발주 조건에 맞는 근거를 살펴볼 수 있어요.',
                          style: TextStyle(
                            color: summaryText,
                            fontSize: 15,
                            height: 1.55,
                          ),
                        ),
                        const SizedBox(height: 18),
                        for (final (index, example)
                            in buyerAssistantExamples.indexed)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: OutlinedButton(
                              key: ValueKey('buyer-assistant-example-$index'),
                              onPressed: () => _send(example: example),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: navy,
                                alignment: Alignment.centerLeft,
                                minimumSize: const Size(0, 44),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                side: const BorderSide(color: summaryBorder),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(9),
                                ),
                              ),
                              child: Text(example),
                            ),
                          ),
                      ] else
                        for (final (index, message) in messages.indexed)
                          _Message(
                            message: message,
                            announce: index == messages.length - 1,
                            menu: widget.menus[message.destination],
                            onNavigate: widget.onNavigate,
                          ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: summaryBorder),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('buyer-assistant-input'),
                          controller: _draft,
                          focusNode: _input,
                          minLines: 1,
                          maxLines: 4,
                          keyboardType: TextInputType.multiline,
                          textInputAction: TextInputAction.newline,
                          decoration: InputDecoration(
                            labelText: _questionHint,
                            alignLabelWithHint: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(9),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _draft,
                        builder: (context, draft, _) => FilledButton(
                          key: const ValueKey('buyer-assistant-send'),
                          style: FilledButton.styleFrom(
                            backgroundColor: blue,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 46),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                          ),
                          onPressed: _canSend(draft) ? () => _send() : null,
                          child: const Text('전송'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.message,
    required this.announce,
    required this.menu,
    required this.onNavigate,
  });

  final AssistantMessage message;
  final bool announce;
  final AssistantMenu? menu;
  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context) {
    final user = message.fromUser;
    final target = menu;
    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: 12,
          left: user ? 26 : 0,
          right: user ? 0 : 12,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: user ? const Color(0xFFEAF1FF) : const Color(0xFFF4F7FB),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  liveRegion: announce,
                  label: user ? '사용자' : buyerAssistantTitle,
                  child: Text(
                    message.text,
                    style: const TextStyle(
                      color: summaryText,
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                ),
                if (target != null) ...[
                  const SizedBox(height: 5),
                  TextButton.icon(
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.arrow_forward, size: 16),
                    style: TextButton.styleFrom(foregroundColor: blue),
                    onPressed: () => onNavigate(target.path),
                    label: Text(target.action),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
