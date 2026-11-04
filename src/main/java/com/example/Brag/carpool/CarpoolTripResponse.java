package com.example.Brag.carpool;

import java.time.Instant;

public record CarpoolTripResponse(
        Long id,
        DriverSummary driver,
        Location origin,
        Location destination,
        Instant departureTime,
        Short totalSeats,
        Short availableSeats,
        Long pricePerSeat,
        String currency,
        CarpoolTripStatus status,
        Instant createdAt
) {

    public static CarpoolTripResponse from(
            CarpoolTrip trip, CarpoolTripRepository.DriverSummaryProjection driver) {
        return new CarpoolTripResponse(
                trip.getId(),
                new DriverSummary(driver.getId(), driver.getFullName(), driver.getPhone(),
                        driver.getVehiclePlate(), driver.getVehicleType()),
                new Location(trip.getOriginText(), trip.getOriginLat(), trip.getOriginLng()),
                new Location(trip.getDestinationText(), trip.getDestinationLat(), trip.getDestinationLng()),
                trip.getDepartureTime(),
                trip.getTotalSeats(),
                trip.getAvailableSeats(),
                trip.getPricePerSeat(),
                "VND",
                trip.getStatus(),
                trip.getCreatedAt());
    }

    public record DriverSummary(Long id, String fullName, String phone, String vehiclePlate, String vehicleType) {
    }

    public record Location(String text, Double lat, Double lng) {
    }
}
