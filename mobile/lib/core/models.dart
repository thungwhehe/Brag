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
    this.vehicle = 'Ô tô',
  });
  final String id, name, email, phone, plate, vehicle;
  final AppRole role;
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

class FareEstimate {
  const FareEstimate(this.km, this.fare);
  final double km;
  final int fare;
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
    pickup: pickup,
    destination: destination,
    estimate: estimate,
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
  const AppFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

String money(int value) {
  final digits = value.toString();
  return '${digits.replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.')} đ';
}

String dateLabel(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} · ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
