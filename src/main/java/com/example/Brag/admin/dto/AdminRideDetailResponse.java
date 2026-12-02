package com.example.Brag.admin.dto;

import com.fasterxml.jackson.annotation.JsonUnwrapped;
import java.time.Instant;
import java.util.List;

/**
 * Chi tiết chuyến cho Admin: các trường của {@link AdminRideResponse} cộng toàn bộ lịch sử mời
 * ({@code dispatchAttempts}, theo thứ tự mời) để demo Cascade Dispatch (FR-16).
 */
public record AdminRideDetailResponse(
        @JsonUnwrapped AdminRideResponse ride,
        List<DispatchAttempt> dispatchAttempts) {

    public record DispatchAttempt(
            Long offerId,
            Long driverId,
            String driverName,
            int radiusKm,
            double distanceKm,
            double score,
            Instant offeredAt,
            Instant expiresAt,
            Instant respondedAt,
            String result) { }
}
