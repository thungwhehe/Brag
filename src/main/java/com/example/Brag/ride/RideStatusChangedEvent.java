package com.example.Brag.ride;

import com.example.Brag.dispatch.RideStatus;
import com.example.Brag.ride.dto.RideResponse;

/**
 * Immutable snapshot taken inside the ride transaction. Both the notification
 * listener and the STOMP publisher consume it only after a successful commit.
 */
public record RideStatusChangedEvent(RideStatus previousStatus, RideResponse ride, String cancelReason) {

    public static final String NO_DRIVER = "NO_DRIVER";

    public RideStatusChangedEvent(RideStatus previousStatus, RideResponse ride) {
        this(previousStatus, ride, ride.cancelReason());
    }

    public Long rideId() { return ride.id(); }
    public Long passengerId() { return ride.passenger().id(); }
    public Long driverId() { return ride.driver() == null ? null : ride.driver().id(); }
    public RideStatus status() { return ride.status(); }
}
