import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'khidma_design.dart';
import 'app_overlay.dart';
import 'community_identity.dart';

class ChatItem {
  const ChatItem({required this.senderId, this.text, this.imageUrl});
  final String senderId;
  final String? text;
  final String? imageUrl;
}

class ChatThread extends StatefulWidget {
  const ChatThread({
    super.key,
    required this.title,
    required this.stream,
    required this.onSendText,
    required this.onSendImage,
    this.notice,
    this.peerId,
    this.subtitle,
  });

  final String title;
  final String? peerId, subtitle;
  final Stream<List<ChatItem>> stream;
  final Future<void> Function(String text) onSendText;
  final Future<void> Function(File file) onSendImage;
  final Widget? notice;

  @override
  State<ChatThread> createState() => _ChatThreadState();
}

class _ChatThreadState extends State<ChatThread> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  final _picker = ImagePicker();
  bool _sendingImage = false;
  bool _sendingText = false;
  int _lastCount = 0;

  String? get _myId => Supabase.instance.client.auth.currentUser?.id;

  void _toEnd({bool animate = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final end = _scroll.position.maxScrollExtent;
      if (animate) {
        _scroll.animateTo(
          end,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      } else {
        _scroll.jumpTo(end);
      }
    });
  }

  void _error(Object e) {
    if (!mounted) return;
    String msg;
    try {
      msg = (e as dynamic).message as String;
    } catch (_) {
      msg = 'Something went wrong.';
    }
    AppOverlay.error('Message not sent', msg);
  }

  Future<void> _sendText() async {
    if (_sendingText || !mounted) return;
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    setState(() => _sendingText = true);
    final draft = _controller.text;
    try {
      await widget.onSendText(text);
      if (mounted && _controller.text == draft) _controller.clear();
    } catch (e) {
      _error(e);
    } finally {
      if (mounted) setState(() => _sendingText = false);
    }
  }

  Future<void> _sendImage() async {
    if (!mounted || _sendingImage) return;
    setState(() => _sendingImage = true);
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 70,
      );
      if (!mounted || picked == null) return;
      await widget.onSendImage(File(picked.path));
    } catch (e) {
      _error(e);
    } finally {
      if (mounted) setState(() => _sendingImage = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.khidma.background,
      appBar: AppBar(
        centerTitle: true,
        title: ChatProfileTitle(
          name: widget.title,
          userId: widget.peerId,
          subtitle: widget.peerId == null
              ? widget.subtitle
              : 'Tap to view profile',
        ),
      ),
      body: Column(
        children: [
          if (widget.notice != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: widget.notice!,
            ),
          Expanded(
            child: StreamBuilder<List<ChatItem>>(
              stream: widget.stream,
              builder: (context, snap) {
                if (snap.hasError ||
                    snap.connectionState == ConnectionState.done) {
                  return const Center(
                    child: Text(
                      'Unable to load messages. Reopen this chat to reconnect.',
                    ),
                  );
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final items = snap.data!;
                if (items.isEmpty) {
                  return Center(
                    child: Text(
                      'Start the conversation...',
                      style: TextStyle(color: context.khidma.mutedInk),
                    ),
                  );
                }
                if (items.length != _lastCount) {
                  final first = _lastCount == 0;
                  _lastCount = items.length;
                  _toEnd(animate: !first);
                }
                return ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  itemCount: items.length,
                  itemBuilder: (context, i) =>
                      _Bubble(item: items[i], mine: items[i].senderId == _myId),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
              decoration: BoxDecoration(
                color: context.khidma.card,
                border: Border(top: BorderSide(color: Color(0xFFF0E5DC))),
              ),
              child: Row(
                children: [
                  IconButton(
                    onPressed: _sendingImage ? null : _sendImage,
                    icon: _sendingImage
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.image_outlined),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendText(),
                      decoration: InputDecoration(
                        hintText: 'Type a message...',
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF5EBE3),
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
                    onPressed: _sendingText ? null : _sendText,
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
  const _Bubble({required this.item, required this.mine});
  final ChatItem item;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final maxW = MediaQuery.of(context).size.width * 0.72;
    final hasImage = item.imageUrl != null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisAlignment: mine
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!mine) ...[
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: context.khidma.softGreen,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.person_rounded,
                size: 18,
                color: context.khidma.primary,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              constraints: BoxConstraints(maxWidth: maxW),
              padding: hasImage
                  ? const EdgeInsets.all(4)
                  : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: mine
                    ? context.khidma.actionSurface
                    : context.khidma.card,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: Radius.circular(mine ? 18 : 4),
                  bottomRight: Radius.circular(mine ? 4 : 18),
                ),
                boxShadow: mine ? null : KhidmaLayout.cardShadow,
              ),
              child: hasImage
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.network(
                        item.imageUrl!,
                        height: 180,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) =>
                            const SizedBox(
                              height: 100,
                              width: 180,
                              child: Center(child: Text('Image unavailable')),
                            ),
                        loadingBuilder: (c, child, p) => p == null
                            ? child
                            : const SizedBox(
                                height: 180,
                                width: 180,
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              ),
                      ),
                    )
                  : Text(
                      item.text ?? '',
                      style: TextStyle(
                        height: 1.4,
                        fontSize: 14.5,
                        color: mine ? Colors.white : context.khidma.ink,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
