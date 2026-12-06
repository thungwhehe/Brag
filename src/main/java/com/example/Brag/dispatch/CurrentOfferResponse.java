package com.example.Brag.dispatch;

import java.math.BigDecimal;
import java.time.Instant;

/** REST and STOMP payload for the driver's one currently pending offer. */
public record CurrentOfferResponse(
        Long offerId,
        Long rideId,
        Point pickup,
        Point dropoff,
        BigDecimal pickupDistanceKm,
        BigDecimal tripDistanceKm,
        long fare,
        BigDecimal surgeMultiplier,
        String currency,
        Passenger passenger,
        Instant offeredAt,
        Instant expiresAt,
        long ttlSeconds
) {
    public record Point(double lat, double lng, String address) {
    }

    public record Passenger(String fullName) {
    }
}
