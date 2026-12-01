import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../data/ai/symptom_ai.dart';
import '../../data/storage/storage.dart';
import '../../shared/widgets.dart';

/// أدوات محاكاة الأعطال لإثبات Loading/Error/Retry وفقد الرد (FR-23/25، AC-UX-02/03).
class DevToolsView extends StatefulWidget {
  const DevToolsView({super.key});
  @override
  State<DevToolsView> createState() => _DevToolsViewState();
}

class _DevToolsViewState extends State<DevToolsView> {
  final f = Get.find<FaultInjector>();
  final ai = Get.find<SymptomAiClient>();
  final url = TextEditingController();

  @override
  void initState() {
    super.initState();
    ai.serverUrl().then((u) => mounted ? setState(() => url.text = u) : null);
  }

  @override
  void dispose() {
    url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('محاكاة الأعطال')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.hourglass_bottom_rounded),
                  title: const Text('قراءة بطيئة (1.5 ثانية)'),
                  value: f.readDelay > Duration.zero,
                  onChanged: (v) =>
                      setState(() => f.readDelay = v ? const Duration(milliseconds: 1500) : Duration.zero),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.cloud_off_rounded),
                  title: const Text('فشل القراءة'),
                  subtitle: const Text('تظهر شاشات الخطأ مع زر إعادة المحاولة'),
                  value: f.failReads,
                  onChanged: (v) => setState(() => f.failReads = v),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.save_outlined),
                  title: const Text('فشل الحفظ'),
                  subtitle: const Text('لا يُحفظ أي شيء ولا يظهر نجاح'),
                  value: f.failWrites,
                  onChanged: (v) => setState(() => f.failWrites = v),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.wifi_tethering_error_rounded),
                  title: const Text('فقد الرد بعد الحفظ (مرة واحدة)'),
                  subtitle: const Text('يُحفظ الحجز لكن يُفقد الرد؛ التطبيق يتحقق قبل التكرار'),
                  value: f.loseNextResponse,
                  onChanged: (v) => setState(() => f.loseNextResponse = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text('خادم تحليل الأعراض', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: url,
                    textDirection: TextDirection.ltr,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(labelText: 'عنوان الخادم', hintText: 'http://192.168.1.10:8787'),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'المتصفح: http://localhost:8787 — محاكي أندرويد: http://10.0.2.2:8787 — هاتف حقيقي: عنوان الكمبيوتر في الشبكة أو عنوان الخادم المستضاف.',
                    style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.tonal(
                    onPressed: () async {
                      await ai.setServerUrl(url.text);
                      url.text = await ai.serverUrl();
                      showSuccess('تم حفظ عنوان الخادم.');
                    },
                    child: const Text('حفظ'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => setState(f.clear),
            icon: const Icon(Icons.healing_rounded),
            label: const Text('إيقاف كل المحاكاة'),
          ),
          const SizedBox(height: 12),
          Text(
            'هذه الأدوات للتجربة فقط وتُعاد عند إعادة تشغيل التطبيق.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
