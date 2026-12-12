package com.example.Brag.ride.dto;

import com.example.Brag.ride.CancelReason;
import jakarta.validation.constraints.NotNull;

/** Body của {@code POST /api/v1/rides/{id}/cancel} (UC-13). */
public record CancelRideRequest(
        @NotNull(message = "reason không được để trống")
        CancelReason reason
) {
}
