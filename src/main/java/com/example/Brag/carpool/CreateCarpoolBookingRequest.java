package com.example.Brag.carpool;

import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;

public record CreateCarpoolBookingRequest(
        @NotNull @Min(1) @Max(8) Integer seats,
        @NotNull @Valid CarpoolLocationRequest pickup) {
}
