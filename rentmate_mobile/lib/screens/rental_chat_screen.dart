import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../services/rental_service.dart';
import '../theme.dart';
import '../widgets/kit.dart';
import '../widgets/ui.dart';

/// Màn hình Chat trong Đơn thuê chuẩn Selmate giữa Chủ đồ & Người thuê.
/// Tự động ẩn số điện thoại khi đơn chưa thanh toán vào Ví tạm giữ (Pending/Approved).
class RentalChatScreen extends StatefulWidget {
  final Rental rental;
  final bool isOwner;
  const RentalChatScreen({super.key, required this.rental, required this.isOwner});

  @override
  State<RentalChatScreen> createState() => _RentalChatScreenState();
}

class _RentalChatScreenState extends State<RentalChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _service = RentalService();

  List<ChatMessage> _messages = const [];
  bool _loading = true;
  bool _sending = false;
  String? _error;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _load(scrollBottom: true);
    _pollTimer = Timer.periodic(const Duration(seconds: 6), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false, bool scrollBottom = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final list = await _service.getMessages(widget.rental.id);
      if (!mounted) return;
      final hadMore = list.length > _messages.length;
      setState(() {
        _messages = list;
        _loading = false;
        _error = null;
      });
      if (scrollBottom || hadMore) _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      if (!silent) {
        setState(() {
          _loading = false;
          _error = errorText(e);
        });
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() {
      _sending = true;
    });
    try {
      final msg = await _service.sendMessage(widget.rental.id, text);
      if (!mounted) return;
      _input.clear();
      setState(() {
        _messages = [..._messages, msg];
      });
      _scrollToBottom();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.rental;
    final otherName = widget.isOwner ? r.renterName : r.ownerName;
    final prePayment = r.status == 'Pending' || r.status == 'Approved';

    return Scaffold(
      appBar: RcAppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(otherName, style: kHead(16, weight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(
              tr('Đơn #{0} · {1}', [r.id, r.itemName]),
              style: kText(12, FontWeight.w400, color: AppColors.muted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          // Hộp nhắc nhở an toàn giao dịch qua Ví tạm giữ ở đầu màn Chat
          Padding(
            padding: const EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 6),
            child: NoticeBox(
              prePayment
                  ? tr('An toàn giao dịch: Mọi thanh toán cần thực hiện qua Ví tạm giữ RentMate. Khi đơn chưa thanh toán, SĐT trong tin nhắn sẽ tự động bị che.')
                  : tr('An toàn giao dịch: Mọi thỏa thuận, thanh toán và bồi thường cần thực hiện trên RentMate để được bảo vệ tiền cọc.'),
              color: prePayment ? AppColors.primary : AppColors.warning,
            ),
          ),
          Expanded(
            child: _loading
                ? const LoadingView()
                : _error != null
                ? ErrorView(message: _error!, onRetry: () => _load(scrollBottom: true))
                : RefreshIndicator(
                    color: AppColors.primary,
                    onRefresh: () => _load(silent: true),
                    child: _messages.isEmpty
                        ? ListView(
                            padding: const EdgeInsets.all(24),
                            children: [
                              const SizedBox(height: 48),
                              EmptyView(
                                icon: Icons.chat_bubble_outline_rounded,
                                title: tr('Chưa có tin nhắn nào'),
                                subtitle: tr('Hãy bắt đầu trao đổi lịch giao nhận hoặc tình trạng đồ ngay tại đây.'),
                              ),
                            ],
                          )
                        : ListView.builder(
                            controller: _scroll,
                            padding: const EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 14),
                            itemCount: _messages.length,
                            itemBuilder: (_, i) => _bubble(_messages[i]),
                          ),
                  ),
          ),
          _composer(),
        ],
      ),
    );
  }

  Widget _bubble(ChatMessage m) {
    final mine = m.isMine;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: mine ? AppColors.primary : AppColors.card,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(mine ? 18 : 4),
            bottomRight: Radius.circular(mine ? 4 : 18),
          ),
          border: mine ? null : Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            if (!mine) ...[
              Text(
                m.senderName,
                style: kText(11.5, FontWeight.w600, color: AppColors.link),
              ),
              const SizedBox(height: 3),
            ],
            Text(
              m.content,
              style: kText(14, FontWeight.w400, color: mine ? Colors.white : AppColors.ink, lh: 20),
            ),
            const SizedBox(height: 4),
            Text(
              fmtDateTime(m.createdAt),
              style: kText(
                10.5,
                FontWeight.w400,
                color: mine ? Colors.white.withValues(alpha: 0.75) : AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _composer() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 1000,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: tr('Nhập tin nhắn trao đổi...'),
                    filled: true,
                    fillColor: AppColors.background,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: const BorderSide(color: AppColors.primary, width: 1.4),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: AppColors.primary,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _sending ? null : _send,
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Center(
                      child: _sending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.send_rounded, size: 20, color: Colors.white),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
