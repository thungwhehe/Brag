package com.example.Brag.ride.dto;

import java.time.Instant;

/**
 * Response của {@code GET /api/v1/rides/{rideId}/driver-location} (FR-06, NFR-01).
 *
 * <p>{@code stale} bằng true khi vị trí cũ hơn 30 giây, theo mô tả Postman Collection.
 */
public record DriverLocationResponse(
        Long rideId,
        Long driverId,
        Double lat,
        Double lng,
        Instant updatedAt,
        boolean stale
) {
}
