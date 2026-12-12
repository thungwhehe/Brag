package com.example.Brag.ride.dto;

import com.example.Brag.user.VehicleType;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;

/** Body của {@code POST /api/v1/rides} (UC-11). */
public record CreateRideRequest(
        @NotNull(message = "pickup không được để trống")
        @Valid
        GeoPointRequest pickup,

        @NotNull(message = "dropoff không được để trống")
        @Valid
        GeoPointRequest dropoff,

        @NotNull(message = "vehicleType không được để trống")
        VehicleType vehicleType,
        @jakarta.validation.constraints.Pattern(regexp = "[0-9a-f]{64}") String routeId,
        @jakarta.validation.constraints.PositiveOrZero Long expectedFare
) {
    public CreateRideRequest(GeoPointRequest pickup, GeoPointRequest dropoff, VehicleType type) {
        this(pickup, dropoff, type, null, null);
    }
}
