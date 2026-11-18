package com.example.Brag.carpool;

/** Người nghe thông báo phải dùng @TransactionalEventListener ở AFTER_COMMIT. */
public record CarpoolBookingConfirmedEvent(Long bookingId, Long tripId, Long passengerId, Long driverId) { }
