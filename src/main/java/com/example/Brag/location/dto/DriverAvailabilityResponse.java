package com.example.Brag.location.dto;

import java.time.Instant;

/** Response của {@code PATCH /api/v1/drivers/me/availability} (UC-08). */
public record DriverAvailabilityResponse(boolean online, Instant updatedAt) {
}
