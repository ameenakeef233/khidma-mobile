import 'package:flutter/material.dart';

import '../services/faq_bot.dart';
import '../widgets/khidma_design.dart';

class _Msg {
  _Msg(this.text, this.fromBot, [this.chips = const []]);
  final String text;
  final bool fromBot;
  final List<String> chips;
}

class ChatBotPage extends StatefulWidget {
  const ChatBotPage({super.key, required this.isDriver, this.onContactAdmin});

  final bool isDriver;

  /// Bila diisi, butang "Contact admin" muncul dalam chip.
  final VoidCallback? onContactAdmin;

  @override
  State<ChatBotPage> createState() => _ChatBotPageState();
}

class _ChatBotPageState extends State<ChatBotPage> {
  static const _adminChip = 'Contact admin';
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  late final List<_Msg> _messages;
  bool _typing = false;

  @override
  void initState() {
    super.initState();
    _messages = [
      _Msg(
        FaqBot.greeting,
        true,
        _withAdmin(FaqBot.topics(isDriver: widget.isDriver)),
      ),
    ];
  }

  List<String> _withAdmin(List<String> chips) =>
      widget.onContactAdmin == null ? chips : [...chips, _adminChip];

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send(String raw) async {
    final text = raw.trim();
    if (text.isEmpty || _typing) return;
    if (text == _adminChip) {
      widget.onContactAdmin?.call();
      return;
    }
    _controller.clear();
    setState(() {
      _messages.add(_Msg(text, false));
      _typing = true;
    });
    _toEnd();

    await Future.delayed(const Duration(milliseconds: 450));
    if (!mounted) return;
    final r = FaqBot.reply(text, isDriver: widget.isDriver);
    setState(() {
      _typing = false;
      _messages.add(_Msg(r.text, true, _withAdmin(r.suggestions)));
    });
    _toEnd();
  }

  @override
  Widget build(BuildContext context) {
    final lastBot = _messages.lastIndexWhere((m) => m.fromBot);

    return Scaffold(
      backgroundColor: context.khidma.background,
      appBar: AppBar(actions: const [], title: const Text('Help & Support')),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              itemCount: _messages.length + (_typing ? 1 : 0),
              itemBuilder: (context, i) {
                if (i == _messages.length) return const _TypingBubble();
                final m = _messages[i];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Bubble(msg: m),
                    if (m.fromBot &&
                        i == lastBot &&
                        !_typing &&
                        m.chips.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(40, 0, 0, 12),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: m.chips
                              .map(
                                (c) => ActionChip(
                                  label: Text(
                                    c,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  backgroundColor: c == _adminChip
                                      ? context.khidma.card
                                      : context.khidma.softGreen,
                                  side: c == _adminChip
                                      ? const BorderSide(
                                          color: Color(0xFFE6DCE2),
                                        )
                                      : BorderSide.none,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  onPressed: () => _send(c),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              decoration: BoxDecoration(
                color: context.khidma.card,
                border: Border(top: BorderSide(color: Color(0xFFF0E8EC))),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _send,
                      decoration: InputDecoration(
                        hintText: 'Type your question...',
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF5F1F3),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: () => _send(_controller.text),
                    style: IconButton.styleFrom(
                      backgroundColor: context.khidma.actionSurface,
                    ),
                    icon: const Icon(
                      Icons.arrow_upward_rounded,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.msg});
  final _Msg msg;

  @override
  Widget build(BuildContext context) {
    final bot = msg.fromBot;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisAlignment: bot
            ? MainAxisAlignment.start
            : MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (bot) ...[
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: context.khidma.softGreen,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.smart_toy_rounded,
                size: 18,
                color: context.khidma.primary,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: bot ? context.khidma.card : context.khidma.actionSurface,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: Radius.circular(bot ? 4 : 18),
                  bottomRight: Radius.circular(bot ? 18 : 4),
                ),
                boxShadow: bot ? KhidmaLayout.cardShadow : null,
              ),
              child: Text(
                msg.text,
                style: TextStyle(
                  height: 1.4,
                  fontSize: 14.5,
                  color: bot ? context.khidma.ink : Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 38, bottom: 10),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: context.khidma.card,
            borderRadius: BorderRadius.circular(18),
          ),
          child: const SizedBox(
            width: 28,
            child: LinearProgressIndicator(minHeight: 3),
          ),
        ),
      ),
    );
  }
}
