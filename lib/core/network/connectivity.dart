import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the device has a network (FT-058). Any interface counts; a
/// captive or dead network still shows up as failed requests, which the
/// timeouts catch. Unknown (no plugin, tests) reads as online.
final onlineProvider = StreamProvider<bool>((ref) async* {
  final connectivity = Connectivity();
  bool online(List<ConnectivityResult> r) =>
      r.any((c) => c != ConnectivityResult.none);
  yield online(await connectivity.checkConnectivity());
  yield* connectivity.onConnectivityChanged.map(online);
});

extension OnlineRead on WidgetRef {
  bool get isOnline => watch(onlineProvider).valueOrNull ?? true;
}
