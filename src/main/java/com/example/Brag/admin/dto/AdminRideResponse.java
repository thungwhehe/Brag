package com.example.Brag.admin.dto;

import com.example.Brag.dispatch.RideStatus;
import com.example.Brag.user.VehicleType;
import java.time.Instant;

/**
 * Một chuyến trong lịch sử Admin, cùng dạng với ride ở Postman thư mục 03 và 06 (FR-16).
 * {@code driver} là null khi chuyến chưa có tài xế nhận.
 */
public record AdminRideResponse(
        Long id,
        RideStatus status,
        Passenger passenger,
        Driver driver,
        Location pickup,
        Location dropoff,
        double distanceKm,
        double surgeMultiplier,
        long fare,
        String currency,
        int searchRadiusKm,
        Instant createdAt,
        Instant acceptedAt,
        Instant arrivedAt,
        Instant startedAt,
        Instant completedAt,
        Instant cancelledAt,
        String cancelReason) {

    public static final String CURRENCY = "VND";

    public record Passenger(Long id, String fullName, String phone) { }

    public record Driver(Long id, String fullName, String phone, String vehiclePlate, VehicleType vehicleType) { }

    public record Location(double lat, double lng, String address) { }
}
