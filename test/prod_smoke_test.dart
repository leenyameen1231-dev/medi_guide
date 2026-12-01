// فحص سريع للقراءة فقط مقابل سيرفر حقيقي: MAWIDI_SERVER=https://... flutter test test/prod_smoke_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mawidi/data/remote/remote_data_source.dart';
import 'package:mawidi/data/remote/server_config.dart';

void main() {
  final url = Platform.environment['MAWIDI_SERVER'];
  test('قراءة الأطباء من السيرفر', () async {
    final ds = RemoteDataSource(ServerConfig.memory(url: url, mode: BackendMode.server));
    final staff = await ds.listStaff();
    expect(staff, isNotEmpty);
  }, skip: url == null ? 'MAWIDI_SERVER غير مضبوط' : null);

  test('عنوان بدون https:// يُصحَّح تلقائياً', () async {
    final cfg = ServerConfig.memory(mode: BackendMode.server);
    await cfg.setUrl('  mawidi-x52q.onrender.com/ ');
    expect(cfg.url, 'https://mawidi-x52q.onrender.com');
  });
}
