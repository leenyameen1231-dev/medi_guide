import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../chat/chat_views.dart';
import '../../data/models/models.dart';
import '../../data/models/views.dart';
import '../../shared/premium.dart';
import '../../shared/widgets.dart';
import '../catalog/catalog_view.dart';
import '../visit_notes/visit_notes.dart';
import 'my_bookings_controller.dart';

class MyBookingsView extends GetView<MyBookingsController> {
  const MyBookingsView({super.key});

  static const _labels = {
    MyBookingsTab.upcoming: 'القادمة',
    MyBookingsTab.past: 'السابقة',
    MyBookingsTab.cancelled: 'الملغاة',
  };

  @override
  Widget build(BuildContext context) {
    return Obx(
      () => AsyncView<List<BookingView>>(
        state: controller.state.value,
        onRetry: controller.load,
        builder: (all) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Obx(
                        () => SegmentedButton<MyBookingsTab>(
                          showSelectedIcon: false,
                          segments: [
                            for (final t in MyBookingsTab.values)
                              ButtonSegment(value: t, label: Text('${_labels[t]} (${controller.count(all, t)})')),
                          ],
                          selected: {controller.tab.value},
                          onSelectionChanged: (s) => controller.tab.value = s.first,
                        ),
                      ),
                    ),
                  ),
                  Obx(
                    () => IconButton(
                      tooltip: controller.newestFirst.value ? 'الأحدث أولاً' : 'الأقدم أولاً',
                      onPressed: () => controller.newestFirst.toggle(),
                      icon: Icon(
                        controller.newestFirst.value ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Obx(() {
                final list = controller.visible(all);
                if (list.isEmpty) {
                  return EmptyState(
                    icon: Icons.event_note_outlined,
                    title: controller.tab.value == MyBookingsTab.upcoming ? 'لا مواعيد قادمة' : 'لا يوجد شيء هنا',
                    message: controller.tab.value == MyBookingsTab.upcoming ? 'احجز موعدك الأول خلال ثوانٍ.' : null,
                    action: controller.tab.value == MyBookingsTab.upcoming
                        ? FilledButton.icon(
                            onPressed: () => startBooking(),
                            icon: const Icon(Icons.add),
                            label: const Text('احجز الآن'),
                          )
                        : null,
                  );
                }
                return RefreshIndicator(
                  onRefresh: controller.load,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => _card(list[i]),
                  ),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(BookingView v) {
    final b = v.booking;
    final actions = <Widget>[];
    if (b.status == BookingStatus.confirmed && b.startsAt.isAfter(controller.now)) {
      final allowed = controller.canCancel(b);
      actions.add(
        BusyButton(
          label: allowed ? 'إلغاء الموعد' : 'الإلغاء غير متاح',
          icon: Icons.close_rounded,
          danger: true,
          onPressed: () async {
            if (!allowed) {
              Get.dialog(
                AlertDialog(
                  icon: const Icon(Icons.support_agent_rounded, size: 36),
                  title: const Text('انتهت مهلة الإلغاء'),
                  content: const Text(
                    'لا يمكن إلغاء الموعد قبل أقل من ساعتين من بدايته. يرجى التواصل مع إدارة المركز.',
                  ),
                  actions: [TextButton(onPressed: Get.back, child: const Text('حسناً'))],
                ),
              );
              return;
            }
            final reason = await textDialog(
              title: 'إلغاء الموعد',
              message: 'سيتم تحرير الموعد لمراجعين آخرين. هل تريد المتابعة؟',
              label: 'السبب (اختياري)',
              confirm: 'تأكيد الإلغاء',
              danger: true,
            );
            if (reason == null) return;
            try {
              await controller.cancel(b.id, reason);
              showSuccess('تم إلغاء الموعد.');
            } catch (e) {
              showError(e);
              controller.load();
            }
          },
        ),
      );
    }
    if (v.hasNote) {
      actions.insert(
        0,
        FilledButton.tonalIcon(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: () => showVisitNoteSheet(v),
          icon: const Icon(Icons.description_rounded, size: 18),
          label: const Text('ملاحظات الطبيب'),
        ),
      );
    }
    if (isUpcoming(v, controller.now)) {
      actions.insert(
        0,
        FilledButton.tonalIcon(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: () => showBookingTicket(v),
          icon: const Icon(Icons.qr_code_2_rounded, size: 18),
          label: const Text('تذكرة الدخول'),
        ),
      );
    }
    if (b.status == BookingStatus.confirmed || b.status == BookingStatus.completed) {
      actions.insert(
        0,
        FilledButton.tonalIcon(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: () => openChatWithDoctor(b.staffId),
          icon: const Icon(Icons.forum_rounded, size: 18),
          label: const Text('مراسلة الطبيب'),
        ),
      );
    }
    if (b.status == BookingStatus.completed) {
      if (v.myRating != null) {
        actions.add(
          Row(mainAxisSize: MainAxisSize.min, children: [const Text('تقييمك: '), Stars(v.myRating!.toDouble())]),
        );
      } else {
        actions.add(
          BusyButton(
            label: 'قيّم زيارتك',
            icon: Icons.star_rounded,
            tonal: true,
            onPressed: () async {
              final r = await showRatingDialog(doctorName: v.staffName);
              if (r == null) return;
              try {
                await controller.review(b.id, r.$1, r.$2);
                showSuccess('شكراً لتقييمك! يساعد المراجعين الآخرين على الاختيار.');
              } catch (e) {
                showError(e);
              }
            },
          ),
        );
      }
    }
    return BookingCard(view: v, now: controller.now, actions: actions);
  }
}
