enum AppRole {
  passenger('Hành khách'),
  driver('Tài xế'),
  admin('Quản trị viên');

  const AppRole(this.label);
  final String label;
}

enum RideStatus {
  searching('Đang tìm tài xế'),
  dispatching('Đang mời tài xế'),
  accepted('Tài xế đang đến'),
  arrived('Tài xế đã đến'),
  inProgress('Đang di chuyển'),
  completed('Hoàn thành'),
  cancelled('Đã hủy');

  const RideStatus(this.label);
  final String label;
  bool get terminal => this == completed || this == cancelled;
  bool get canCancel => [searching, dispatching, accepted].contains(this);
}

enum VehicleType {
  motorbike('MOTORBIKE', 'Xe máy'),
  car4('CAR_4', 'Ô tô 4 chỗ'),
  car7('CAR_7', 'Ô tô 7 chỗ');

  const VehicleType(this.code, this.label);
  final String code, label;
}

class Place {
  const Place(
    this.label,
    this.lat,
    this.lng, {
    this.name,
    this.address,
    this.landmark = '',
  });
  final String? name, address;
  final String landmark;
  String get meetingLabel => landmark.isEmpty ? label : '$label · $landmark';

  /// The name given to a place dropped on the map, which says nothing about
  /// where it is.
  static const pinnedName = 'Vị trí đã ghim';

  /// What the passenger sees in route rows: the place's own name, else the
  /// first part of its address ("Gần 12 Phố Huế", not the ward, district and
  /// city after it). [label] keeps the full text sent to the server.
  String get shortLabel {
    final own = name?.trim() ?? '';
    if (own.isNotEmpty && own != pinnedName) return own;
    final parts = [
      for (final part in label.split(','))
        if (part.trim().isNotEmpty) part.trim(),
    ];
    if (parts.isEmpty) return label;
    // A bare house number ("12", "Gần 12A") needs its street to mean anything.
    if (parts.length > 1 &&
        RegExp(r'^(Gần\s+)?(Số\s+)?\d[\w/-]*$').hasMatch(parts.first)) {
      return '${parts[0]} ${parts[1]}';
    }
    return parts.first;
  }

  String get shortMeetingLabel =>
      landmark.isEmpty ? shortLabel : '$shortLabel · $landmark';
  final String label;
  final double lat, lng;
  static const pickup = Place('Đại học Bách khoa Hà Nội', 21.0049, 105.8431);
  static const destination = Place('Công viên Thống Nhất', 21.0171, 105.8413);
}

class Account {
  const Account({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.role,
    this.active = true,
    this.approved = false,
    this.online = false,
    this.plate = '',
    this.vehicle = 'Ô tô 4 chỗ',
  });
  final String id, name, email, phone, plate, vehicle;
  final AppRole role;
  VehicleType get vehicleType => VehicleType.values.firstWhere(
    (type) => type.label == vehicle,
    orElse: () => VehicleType.car4, // Existing 'Ô tô' accounts.
  );
  final bool active, approved, online;
  Account copyWith({bool? active, bool? approved, bool? online}) => Account(
    id: id,
    name: name,
    email: email,
    phone: phone,
    role: role,
    active: active ?? this.active,
    approved: approved ?? this.approved,
    online: online ?? this.online,
    plate: plate,
    vehicle: vehicle,
  );
}

/// For preview pricing only. The real backend receives the id, never the distance.
typedef RoadChoice = ({String id, double km});

class FareEstimate {
  const FareEstimate(
    this.km,
    this.fare, {
    this.vehicleType = VehicleType.car4,
    this.routeId,
    this.surge = 1,
  });
  final String? routeId;
  final VehicleType vehicleType;
  final double km;
  final int fare;

  /// FR-28: peak-hour multiplier already included in [fare], 1 to 2.
  final double surge;
  bool get surged => surge > 1;
}

/// A surge multiplier as people read it: ×1,5.
String multiplier(double value) {
  final text = value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  return '×${text.replaceAll('.', ',')}';
}

class Ride {
  const Ride({
    required this.id,
    required this.passengerId,
    required this.pickup,
    required this.destination,
    required this.estimate,
    required this.createdAt,
    required this.status,
    this.driverId,
    this.offeredTo,
    this.expiresAt,
    this.driverPosition,
    this.passengerPosition,
    this.driverPositionAt,
    this.passengerPositionAt,
  });
  final String id, passengerId;
  final String? driverId, offeredTo;
  final Place pickup, destination;
  final FareEstimate estimate;
  final DateTime createdAt;
  final DateTime? expiresAt;
  final RideStatus status;
  final Place? driverPosition, passengerPosition;
  final DateTime? driverPositionAt, passengerPositionAt;
  Ride copyWith({
    Place? pickup,
    Place? destination,
    FareEstimate? estimate,
    RideStatus? status,
    String? driverId,
    String? offeredTo,
    DateTime? expiresAt,
    Place? driverPosition,
    Place? passengerPosition,
    DateTime? driverPositionAt,
    DateTime? passengerPositionAt,
    bool clearPassengerPosition = false,
  }) => Ride(
    id: id,
    passengerId: passengerId,
    pickup: pickup ?? this.pickup,
    destination: destination ?? this.destination,
    estimate: estimate ?? this.estimate,
    createdAt: createdAt,
    status: status ?? this.status,
    driverId: driverId ?? this.driverId,
    offeredTo: offeredTo ?? this.offeredTo,
    expiresAt: expiresAt ?? this.expiresAt,
    driverPosition: driverPosition ?? this.driverPosition,
    passengerPosition: clearPassengerPosition
        ? null
        : passengerPosition ?? this.passengerPosition,
    driverPositionAt: driverPositionAt ?? this.driverPositionAt,
    passengerPositionAt: clearPassengerPosition
        ? null
        : passengerPositionAt ?? this.passengerPositionAt,
  );
}

class AppFailure implements Exception {
  const AppFailure(this.message, {this.code});
  final String message;

  /// The backend error code, such as `FARE_CHANGED`, when there is one.
  final String? code;
  @override
  String toString() => message;
}

String money(int value) {
  final digits = value.toString();
  return '${digits.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.')} đ';
}

String dateLabel(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} · ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';

/// One entry of the notification centre (FR-30, `GET /notifications`).
class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAt,
    this.read = false,
    this.refType,
    this.refId,
  });
  final String id, type, title, body;

  /// What the notification points to: `RIDE`, `CARPOOL_TRIP`,
  /// `CARPOOL_BOOKING` or `DRIVER_PROFILE`.
  final String? refType, refId;
  final bool read;
  final DateTime createdAt;

  String? get rideId => refType == 'RIDE' ? refId : null;
  bool get carpool => type.startsWith('CARPOOL_');

  AppNotification asRead() => AppNotification(
    id: id,
    type: type,
    title: title,
    body: body,
    createdAt: createdAt,
    read: true,
    refType: refType,
    refId: refId,
  );
}
