import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme.dart';
import '../../core/center_time.dart';
import '../../core/format.dart';
import '../../data/models/models.dart';
import '../../data/models/views.dart';
import '../../data/repositories.dart';
import '../../shared/async_state.dart';
import '../../shared/widgets.dart';
import '../auth/session_controller.dart';

/// قائمة المحادثات + عدد غير المقروء (للتبويب).
class ChatListController extends GetxController {
  ChatListController(this._repo);
  final BookingRepository _repo;

  final state = Rx<AsyncState<List<Conversation>>>(const AsyncState.loading());
  Timer? _timer;

  int get unread => (state.value.data ?? const []).fold(0, (a, c) => a + c.unread);

  @override
  void onInit() {
    super.onInit();
    load();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => load());
  }

  @override
  void onClose() {
    _timer?.cancel();
    super.onClose();
  }

  Future<void> load() async {
    if (Get.find<SessionController>().isGuest) return;
    await state.load(_repo.conversations);
  }
}

/// يفتح (أو ينشئ) محادثة المريض مع طبيب ثم يعرضها.
Future<void> openChatWithDoctor(String staffId) async {
  try {
    final c = await Get.find<BookingRepository>().openConversation(staffId);
    await Get.to(() => ChatView(conversation: c));
    if (Get.isRegistered<ChatListController>()) Get.find<ChatListController>().load();
  } catch (e) {
    showError(e);
  }
}

String _when(DateTime utc) {
  final today = CenterTime.instance.today(DateTime.now().toUtc());
  final d = dateOf(utc);
  if (d == today) return timeOf(utc);
  if (d == today.addDays(-1)) return 'أمس';
  return dateShort(d);
}

class ConversationsView extends GetView<ChatListController> {
  const ConversationsView({super.key});

  @override
  Widget build(BuildContext context) {
    final isCustomer = Get.find<SessionController>().role == Role.customer;
    final cs = Theme.of(context).colorScheme;
    return Obx(
      () => AsyncView<List<Conversation>>(
        state: controller.state.value,
        onRetry: controller.load,
        isEmpty: (l) => l.isEmpty,
        emptyIcon: Icons.forum_outlined,
        emptyTitle: 'لا محادثات بعد',
        emptyMessage: isCustomer
            ? 'بعد حجز موعد، يمكنك مراسلة طبيبك من صفحته أو من «مواعيدي».'
            : 'تظهر هنا رسائل مرضاك.',
        builder: (list) => RefreshIndicator(
          onRefresh: controller.load,
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 100),
            itemCount: list.length + 1,
            separatorBuilder: (_, _) => const SizedBox(height: 6),
            itemBuilder: (_, i) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
                  child: Row(
                    children: [
                      const Icon(Icons.lock_rounded, size: 15, color: AppColors.gold),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'محادثات خاصة بينك وبين ${isCustomer ? 'أطبائك' : 'مرضاك'} فقط — لا تراها الإدارة.',
                          style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ),
                );
              }
              final c = list[i - 1];
              return Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  leading: Avatar(c.title, color: isCustomer ? AppColors.role(Role.staff) : AppColors.navyMid),
                  title: Row(
                    children: [
                      Expanded(
                        child: Text(
                          c.title,
                          style: TextStyle(fontWeight: c.unread > 0 ? FontWeight.w800 : FontWeight.w600),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(_when(c.lastAt), style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
                    ],
                  ),
                  subtitle: Row(
                    children: [
                      if (!c.isOpen) ...[
                        Icon(Icons.lock_outline_rounded, size: 14, color: cs.outline),
                        const SizedBox(width: 4),
                      ],
                      Expanded(
                        child: Text(
                          c.lastMessage == null ? 'ابدأ المحادثة' : '${c.lastFromMe ? 'أنت: ' : ''}${c.lastMessage}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c.unread > 0 ? cs.onSurface : cs.onSurfaceVariant),
                        ),
                      ),
                      if (c.unread > 0)
                        Container(
                          margin: const EdgeInsetsDirectional.only(start: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(gradient: AppColors.goldGradient, borderRadius: BorderRadius.circular(12)),
                          child: Text(
                            '${c.unread}',
                            style: const TextStyle(color: AppColors.navyDeep, fontWeight: FontWeight.w800, fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                  onTap: () async {
                    await Get.to(() => ChatView(conversation: c));
                    controller.load();
                  },
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class ChatView extends StatefulWidget {
  const ChatView({super.key, required this.conversation});
  final Conversation conversation;
  @override
  State<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<ChatView> {
  final repo = Get.find<BookingRepository>();
  final input = TextEditingController();
  final scroll = ScrollController();
  final List<ChatMessage> messages = [];
  late Conversation conv = widget.conversation;
  Timer? timer;
  bool loading = true;
  bool sending = false;
  String? error;

  bool get isDoctor => Get.find<SessionController>().role == Role.staff;

  @override
  void initState() {
    super.initState();
    _refresh(initial: true);
    timer = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  @override
  void dispose() {
    timer?.cancel();
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> _refresh({bool initial = false}) async {
    try {
      final fresh = await repo.messages(conv.id, after: messages.isEmpty ? null : messages.last.createdAt);
      final ids = messages.map((m) => m.id).toSet();
      final added = fresh.where((m) => !ids.contains(m.id)).toList();
      if (added.isNotEmpty || initial) {
        setState(() {
          messages.addAll(added);
          loading = false;
          error = null;
        });
        if (added.any((m) => !m.fromMe) || initial) await repo.markConversationRead(conv.id);
        _scrollToEnd();
      }
    } catch (e) {
      if (initial && mounted) {
        setState(() {
          loading = false;
          error = AppFailureText.of(e);
        });
      }
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scroll.hasClients) {
        scroll.animateTo(scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _send() async {
    final text = input.text.trim();
    if (text.isEmpty || sending) return;
    setState(() => sending = true);
    try {
      final m = await repo.sendMessage(conv.id, text);
      input.clear();
      setState(() => messages.add(m));
      _scrollToEnd();
    } catch (e) {
      showError(e);
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> _toggleOpen() async {
    try {
      final c = await repo.setConversationOpen(conv.id, !conv.isOpen);
      setState(() => conv = c);
      showSuccess(c.isOpen ? 'أُعيد فتح المحادثة.' : 'أُغلقت المحادثة. لن يتمكن المريض من الإرسال.');
    } catch (e) {
      showError(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            Avatar(conv.title, color: isDoctor ? AppColors.navyMid : AppColors.role(Role.staff), radius: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(conv.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  if (conv.subtitle.isNotEmpty)
                    Text(conv.subtitle, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (isDoctor)
            IconButton(
              tooltip: conv.isOpen ? 'إغلاق المحادثة' : 'إعادة فتح المحادثة',
              onPressed: _toggleOpen,
              icon: Icon(conv.isOpen ? Icons.lock_open_rounded : Icons.lock_rounded),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: loading
                ? const LoadingState()
                : error != null
                ? Center(child: Text(error!))
                : messages.isEmpty
                ? EmptyState(
                    icon: Icons.chat_bubble_outline_rounded,
                    title: 'ابدأ المحادثة',
                    message: isDoctor ? null : 'اكتب سؤالك للطبيب. للحالات الطارئة اتصل بالإسعاف 110.',
                  )
                : ListView.builder(
                    controller: scroll,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                    itemCount: messages.length,
                    itemBuilder: (_, i) {
                      final m = messages[i];
                      final showDay = i == 0 || dateOf(messages[i - 1].createdAt) != dateOf(m.createdAt);
                      return Column(
                        children: [
                          if (showDay)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Text(
                                dateLong(dateOf(m.createdAt)),
                                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                              ),
                            ),
                          _Bubble(m),
                        ],
                      );
                    },
                  ),
          ),
          if (!conv.isOpen)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              color: cs.surfaceContainerHighest,
              child: Text(
                isDoctor ? 'المحادثة مغلقة. أعد فتحها من القفل في الأعلى.' : 'أغلق الطبيب هذه المحادثة. احجز موعداً جديداً للتواصل.',
                textAlign: TextAlign.center,
                style: TextStyle(color: cs.onSurfaceVariant),
              ),
            )
          else
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: input,
                        minLines: 1,
                        maxLines: 5,
                        maxLength: 2000,
                        textInputAction: TextInputAction.newline,
                        decoration: const InputDecoration(hintText: 'اكتب رسالة…', counterText: ''),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 52,
                      height: 52,
                      child: Material(
                        shape: const CircleBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: Ink(
                          decoration: const BoxDecoration(gradient: AppColors.goldGradient),
                          child: InkWell(
                            onTap: sending ? null : _send,
                            child: sending
                                ? const Padding(
                                    padding: EdgeInsets.all(15),
                                    child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.navyDeep),
                                  )
                                : const Icon(Icons.send_rounded, color: AppColors.navyDeep),
                          ),
                        ),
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
  const _Bubble(this.m);
  final ChatMessage m;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final mine = m.fromMe;
    return Align(
      alignment: mine ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.75),
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
        decoration: BoxDecoration(
          gradient: mine ? AppColors.heroGradient : null,
          color: mine ? null : cs.surfaceContainerHigh,
          borderRadius: BorderRadiusDirectional.only(
            topStart: const Radius.circular(18),
            topEnd: const Radius.circular(18),
            bottomStart: Radius.circular(mine ? 4 : 18),
            bottomEnd: Radius.circular(mine ? 18 : 4),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(m.body, style: TextStyle(color: mine ? Colors.white : cs.onSurface, height: 1.45)),
            const SizedBox(height: 4),
            Text(
              timeOf(m.createdAt),
              style: TextStyle(fontSize: 10.5, color: mine ? AppColors.goldLight : cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

/// نص خطأ موحد للعرض.
class AppFailureText {
  static String of(Object e) => e.toString();
}
