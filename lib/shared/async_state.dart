import 'package:get/get.dart';

import '../core/errors.dart';

enum LoadStatus { loading, data, error }

/// حالة تحميل موحدة: Loading / Data (قد تكون فارغة) / Error (FR-23).
class AsyncState<T> {
  const AsyncState._(this.status, this.data, this.failure);
  const AsyncState.loading([T? previous]) : this._(LoadStatus.loading, previous, null);
  const AsyncState.data(T value) : this._(LoadStatus.data, value, null);
  const AsyncState.error(AppFailure f) : this._(LoadStatus.error, null, f);

  final LoadStatus status;
  final T? data;
  final AppFailure? failure;

  bool get isLoading => status == LoadStatus.loading;
  bool get hasData => data != null;
}

extension AsyncLoad<T> on Rx<AsyncState<T>> {
  /// يحمّل ويضبط الحالة؛ يحتفظ بالبيانات السابقة أثناء التحديث.
  Future<void> load(Future<T> Function() fetch) async {
    // لا إشعار متزامن إن كانت الحالة تحميلاً أصلاً (قد نكون داخل build).
    if (!value.isLoading) value = AsyncState.loading(value.data);
    try {
      value = AsyncState.data(await fetch());
    } catch (e) {
      value = AsyncState.error(AppFailure.wrap(e));
    }
  }
}
