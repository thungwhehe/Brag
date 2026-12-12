package com.example.Brag.ride.dto;

import com.example.Brag.dispatch.RideStatus;
import com.example.Brag.ride.Ride;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.User;
import com.example.Brag.user.VehicleType;
import java.math.BigDecimal;
import java.time.Instant;

/**
 * Response dùng chung cho mọi API trả về một chuyến (tạo, chi tiết, hủy).
 * Cấu trúc khớp nguyên văn response mẫu trong Postman Collection thư mục 03 và 05.
 */
public record RideResponse(
        Long id,
        RideStatus status,
        Person passenger,
        Driver driver,
        Point pickup,
        Point dropoff,
        BigDecimal distanceKm,
        BigDecimal surgeMultiplier,
        long fare,
        String currency,
        int searchRadiusKm,
        Instant createdAt,
        Instant acceptedAt,
        Instant arrivedAt,
        Instant startedAt,
        Instant completedAt,
        Instant cancelledAt,
        String cancelReason,
        VehicleType vehicleType,
        String routeId
) {

    public static final String CURRENCY_VND = "VND";

    public static RideResponse from(Ride ride, DriverProfile driverProfile) {
        User passenger = ride.getPassenger();

        Driver driver = null;
        if (ride.getDriver() != null) {
            User d = ride.getDriver();
            driver = new Driver(d.getId(), d.getFullName(), d.getPhone(),
                    driverProfile == null ? null : driverProfile.getVehiclePlate(),
                    driverProfile == null ? null : driverProfile.getVehicleType());
        }

        return new RideResponse(
                ride.getId(),
                ride.getStatus(),
                new Person(passenger.getId(), passenger.getFullName(), passenger.getPhone()),
                driver,
                new Point(ride.getPickupLat(), ride.getPickupLng(), ride.getPickupAddress()),
                new Point(ride.getDropoffLat(), ride.getDropoffLng(), ride.getDropoffAddress()),
                ride.getDistanceKm(),
                ride.getSurgeMultiplier(),
                ride.getFare(),
                CURRENCY_VND,
                ride.getSearchRadiusKm() == null ? 3 : ride.getSearchRadiusKm(),
                ride.getCreatedAt(),
                ride.getAcceptedAt(),
                ride.getArrivedAt(),
                ride.getStartedAt(),
                ride.getCompletedAt(),
                ride.getCancelledAt(),
                ride.getCancelReason(), ride.getVehicleType(), ride.getRouteId());
    }

    public record Person(Long id, String fullName, String phone) {
    }

    public record Driver(Long id, String fullName, String phone, String vehiclePlate, VehicleType vehicleType) {
    }

    public record Point(double lat, double lng, String address) {
    }
}
