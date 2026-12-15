package com.example.Brag.location.dto;

import jakarta.validation.constraints.NotNull;

/** Body của {@code PATCH /api/v1/drivers/me/availability} (UC-08). */
public record DriverAvailabilityRequest(
        @NotNull(message = "online không được để trống")
        Boolean online
) {
}
