import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/native/native_bridge.dart';
import 'models/intercom.dart';
import 'models/app_user.dart';
import 'models/group.dart';
import 'models/live_position.dart';
import 'models/route.dart';
import 'models/sos.dart';
import 'models/touring.dart';
import 'repositories/repositories.dart';

final nativeBridgeProvider = Provider<NativeBridge>((ref) => NativeBridge.instance);

final authRepositoryProvider = Provider((ref) => AuthRepository(ref.watch(nativeBridgeProvider)));
final groupRepositoryProvider = Provider((ref) => GroupRepository(ref.watch(nativeBridgeProvider)));
final touringRepositoryProvider = Provider((ref) => TouringRepository(ref.watch(nativeBridgeProvider)));
final routeRepositoryProvider = Provider((ref) => RouteRepository(ref.watch(nativeBridgeProvider)));
final sosRepositoryProvider = Provider((ref) => SosRepository(ref.watch(nativeBridgeProvider)));
final pushRepositoryProvider = Provider((ref) => PushRepository(ref.watch(nativeBridgeProvider)));
final intercomRepositoryProvider = Provider((ref) => IntercomRepository(ref.watch(nativeBridgeProvider)));
final intercomStateProvider = StreamProvider<IntercomState>((ref) => ref.watch(intercomRepositoryProvider).state());
final trackingRepositoryProvider = Provider((ref) => TrackingRepository(ref.watch(nativeBridgeProvider)));

final authStateProvider = StreamProvider<AppUser?>((ref) => ref.watch(authRepositoryProvider).authState());
final currentUidProvider = Provider<String?>((ref) => ref.watch(authStateProvider).value?.uid);

final myGroupsProvider = StreamProvider.autoDispose<List<TouringGroup>>(
  (ref) => ref.watch(groupRepositoryProvider).myGroups(),
);

final groupProvider = StreamProvider.autoDispose.family<TouringGroup?, String>(
  (ref, id) => ref.watch(groupRepositoryProvider).group(id),
);

final groupMembersProvider = FutureProvider.autoDispose.family<List<AppUser>, String>((ref, id) {
  // Muat ulang daftar anggota setiap memberIds berubah.
  ref.watch(groupProvider(id).select((g) => g.value?.memberIds.length));
  return ref.watch(groupRepositoryProvider).members(id);
});

final groupTouringsProvider = StreamProvider.autoDispose.family<List<Touring>, String>(
  (ref, groupId) => ref.watch(touringRepositoryProvider).byGroup(groupId),
);

final myTouringsProvider = StreamProvider.autoDispose<List<Touring>>(
  (ref) => ref.watch(touringRepositoryProvider).mine(),
);

final touringProvider = StreamProvider.autoDispose.family<Touring?, String>(
  (ref, id) => ref.watch(touringRepositoryProvider).touring(id),
);

typedef DiscoverFilter = ({String? province, String? city});

final discoverProvider = StreamProvider.autoDispose.family<List<Touring>, DiscoverFilter>(
  (ref, f) => ref.watch(touringRepositoryProvider).discover(province: f.province, city: f.city),
);

final activeTrackingProvider = StreamProvider<String?>(
  (ref) => ref.watch(trackingRepositoryProvider).activeTouring(),
);

final livePositionsProvider = StreamProvider.autoDispose.family<List<LivePosition>, String>(
  (ref, touringId) => ref.watch(trackingRepositoryProvider).live(touringId),
);

final touringRouteProvider = StreamProvider.autoDispose.family<TouringRoute?, String>(
  (ref, touringId) => ref.watch(routeRepositoryProvider).route(touringId),
);

/// SOS yang masih aktif di satu touring.
final activeSosProvider = StreamProvider.autoDispose.family<List<SosAlert>, String>(
  (ref, touringId) => ref.watch(sosRepositoryProvider).active(touringId),
);
