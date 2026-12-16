import '../models.dart';

typedef Json = Map<String, dynamic>;

Json placeJson(Place place) => {
  'label': place.label,
  'lat': place.lat,
  'lng': place.lng,
  'name': place.name,
  'address': place.address,
  'landmark': place.landmark,
};

Place readPlace(Json json) => Place(
  json['label'] as String,
  (json['lat'] as num).toDouble(),
  (json['lng'] as num).toDouble(),
  name: json['name'] as String?,
  address: json['address'] as String?,
  landmark: json['landmark'] as String,
);

Json accountJson(Account account) => {
  'id': account.id,
  'name': account.name,
  'email': account.email,
  'phone': account.phone,
  'role': account.role.name,
  'active': account.active,
  'approved': account.approved,
  'online': account.online,
  'plate': account.plate,
  'vehicle': account.vehicle,
};

Account readAccount(Json json) => Account(
  id: json['id'],
  name: json['name'],
  email: json['email'],
  phone: json['phone'],
  role: AppRole.values.byName(json['role']),
  active: json['active'],
  approved: json['approved'],
  online: json['online'],
  plate: json['plate'],
  vehicle: json['vehicle'],
);

VehicleType readVehicleType(String? code) {
  if (code == null) return VehicleType.car4;
  return VehicleType.values.firstWhere(
    (type) => type.code == code,
    orElse: () => throw const FormatException('Loại phương tiện không hợp lệ.'),
  );
}

Json fareJson(FareEstimate fare) => {
  'km': fare.km,
  'routeId': fare.routeId,
  'fare': fare.fare,
  'vehicleType': fare.vehicleType.code,
};
FareEstimate readFare(Json json) => FareEstimate(
  (json['km'] as num).toDouble(),
  json['fare'],
  vehicleType: readVehicleType(json['vehicleType']),
  routeId: json['routeId'] as String?,
);

Json rideJson(Ride ride, {required bool sharePositions}) => {
  'id': ride.id,
  'passengerId': ride.passengerId,
  'driverId': ride.driverId,
  'offeredTo': ride.offeredTo,
  'status': ride.status.name,
  'pickup': placeJson(ride.pickup),
  'destination': placeJson(ride.destination),
  'estimate': fareJson(ride.estimate),
  'createdAt': ride.createdAt.toUtc().toIso8601String(),
  'expiresAt': ride.expiresAt?.toUtc().toIso8601String(),
  if (sharePositions && !ride.status.terminal) ...{
    if (ride.driverPosition case final place?)
      'driverPosition': placeJson(place),
    if (ride.passengerPosition case final place?
        when ride.passengerPositionAt != null &&
            DateTime.now().difference(ride.passengerPositionAt!) <
                const Duration(seconds: 30))
      'passengerPosition': placeJson(place),
    'driverPositionAt': ride.driverPositionAt?.toUtc().toIso8601String(),
    'passengerPositionAt': ride.passengerPositionAt?.toUtc().toIso8601String(),
  },
};

Ride readRide(Json json) => Ride(
  id: json['id'],
  passengerId: json['passengerId'],
  driverId: json['driverId'],
  offeredTo: json['offeredTo'],
  pickup: readPlace(json['pickup']),
  destination: readPlace(json['destination']),
  estimate: readFare(json['estimate']),
  status: RideStatus.values.byName(json['status']),
  createdAt: DateTime.parse(json['createdAt']),
  expiresAt: _date(json['expiresAt']),
  driverPosition: json['driverPosition'] == null
      ? null
      : readPlace(json['driverPosition']),
  passengerPosition: json['passengerPosition'] == null
      ? null
      : readPlace(json['passengerPosition']),
  driverPositionAt: _date(json['driverPositionAt']),
  passengerPositionAt: _date(json['passengerPositionAt']),
);

DateTime? _date(String? text) => text == null ? null : DateTime.parse(text);
