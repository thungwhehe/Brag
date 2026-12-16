import '../models.dart';

/// Contract owned by TV5. Backend DTOs/endpoints remain subject to team contracts.
abstract class BragRepository {
  Stream<int> get changes;
  Account? get currentUser;
  List<Account> get accounts;
  List<Ride> get rides;
  Account? account(String id);
  Future<Account?> restoreSession();
  Future<Account> login(String email, String password);
  Future<void> logout();
  Future<void> register({
    required String name,
    required String email,
    required String phone,
    required String password,
  });
  Future<FareEstimate> estimate(
    Place from,
    Place to, {
    RoadChoice? road,
    VehicleType vehicleType = VehicleType.car4,
  });
  Future<Ride> book(
    Place from,
    Place to, {
    FareEstimate? quote,
    VehicleType vehicleType = VehicleType.car4,
  });
  Future<void> cancel(String rideId);
  Future<void> setOnline(bool online);
  Future<void> respond(String rideId, bool accept);
  Future<void> advance(String rideId);
  Future<void> refreshRide(String rideId);
  Future<void> updateLocation(Place position, {String? rideId});
  Future<void> stopSharingLocation({String? rideId});
  Future<void> createDriver({
    required String name,
    required String email,
    required String phone,
    required String password,
    required String plate,
    required String vehicle,
  });
  Future<void> approve(String accountId);
  Future<void> setActive(String accountId, bool active);
  void dispose();
}

/// One page of a passenger's rides, newest first.
typedef RideHistoryPage = ({List<Ride> rides, bool hasMore});

/// FR-03: the passenger's ride history. Repositories without it (the shared
/// preview) do not offer the screen.
abstract interface class RideHistorySource {
  /// Page [page] (from 0) of the signed-in passenger's rides, newest first.
  Future<RideHistoryPage> rideHistory({int page = 0});
}

/// The notification centre (FR-30). Repositories without one (the shared
/// preview) simply do not show the bell.
abstract interface class NotificationSource {
  /// Newest first. Holds the pages loaded so far plus pushed notifications.
  List<AppNotification> get notifications;
  int get unreadCount;
  bool get hasMoreNotifications;

  /// Reloads the first page, or appends the next one when [more] is true.
  Future<void> loadNotifications({bool more = false});
  Future<void> markNotificationRead(String id);
  Future<void> markAllNotificationsRead();
}
