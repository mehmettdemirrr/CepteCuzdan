import 'package:cepte_cuzdan/features/budget/alert_notifier.dart';

/// Gösterilen bildirimleri kaydeden sahte bildirimci.
class FakeAlertNotifier implements AlertNotifier {
  final shown = <({int id, String title, String body})>[];

  /// `true` ise [cancelAll] hata verir.
  bool failCancel = false;

  @override
  Future<void> init() async {}

  @override
  Future<void> cancelAll() async {
    if (failCancel) throw StateError('bildirim');
    shown.clear();
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
  }) async {
    shown.add((id: id, title: title, body: body));
  }
}
