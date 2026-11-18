package com.example.Brag.carpool;

import com.example.Brag.user.User;
import java.time.Instant;

public record CarpoolBookingResponse(Long id, Long tripId, Passenger passenger, Short seats,
        CarpoolTripResponse.Location pickup, CarpoolBookingStatus status, Long totalPrice,
        String currency, Instant createdAt, Instant pickedUpAt) {

    static CarpoolBookingResponse from(CarpoolBooking booking, User passenger) {
        return new CarpoolBookingResponse(booking.getId(), booking.getTripId(),
                new Passenger(passenger.getId(), passenger.getFullName(), passenger.getPhone()),
                booking.getSeats(), new CarpoolTripResponse.Location(booking.getPickupText(),
                booking.getPickupLat(), booking.getPickupLng()), booking.getStatus(),
                Math.multiplyExact(booking.getTrip().getPricePerSeat(), (long) booking.getSeats()),
                "VND", booking.getCreatedAt(), booking.getPickedUpAt());
    }

    public record Passenger(Long id, String fullName, String phone) { }
}
