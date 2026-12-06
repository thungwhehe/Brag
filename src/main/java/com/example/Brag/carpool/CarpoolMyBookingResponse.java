package com.example.Brag.carpool;

import com.example.Brag.user.User;
import java.time.Instant;

/** GET bookings/mine có thêm thông tin chuyến theo response mẫu đã chốt. */
public record CarpoolMyBookingResponse(Long id, Long tripId, CarpoolBookingResponse.Passenger passenger,
        Short seats, CarpoolTripResponse.Location pickup, CarpoolBookingStatus status, Long totalPrice,
        String currency, Instant createdAt, Instant pickedUpAt, TripSummary trip) {
    public record TripSummary(Long id, CarpoolTripResponse.Location origin,
            CarpoolTripResponse.Location destination, Instant departureTime, CarpoolTripStatus status,
            CarpoolTripResponse.DriverSummary driver) { }

    static CarpoolMyBookingResponse from(CarpoolBooking booking, User passenger, CarpoolTripResponse trip) {
        CarpoolBookingResponse b = CarpoolBookingResponse.from(booking, passenger);
        return new CarpoolMyBookingResponse(b.id(), b.tripId(), b.passenger(), b.seats(), b.pickup(),
                b.status(), b.totalPrice(), b.currency(), b.createdAt(), b.pickedUpAt(),
                new TripSummary(trip.id(), trip.origin(), trip.destination(), trip.departureTime(), trip.status(), trip.driver()));
    }
}
