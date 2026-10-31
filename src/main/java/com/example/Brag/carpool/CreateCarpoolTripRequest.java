package com.example.Brag.carpool;

import jakarta.validation.Valid;
import jakarta.validation.constraints.Future;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.PositiveOrZero;
import java.time.Instant;

public record CreateCarpoolTripRequest(
        @NotNull @Valid CarpoolLocationRequest origin,
        @NotNull @Valid CarpoolLocationRequest destination,
        @NotNull @Future Instant departureTime,
        @NotNull @Min(1) @Max(8) Integer totalSeats,
        @NotNull @PositiveOrZero Long pricePerSeat
) {
}
