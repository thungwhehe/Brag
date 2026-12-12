package com.example.Brag.notification;

/** Loại thông báo, khớp ràng buộc ck_notification_type trong V2__notifications.sql. */
public enum NotificationType {
    DRIVER_APPROVED,
    ACCOUNT_LOCKED,
    RIDE_ACCEPTED,
    RIDE_DRIVER_ARRIVED,
    RIDE_COMPLETED,
    RIDE_CANCELLED,
    RIDE_NO_DRIVER,
    CARPOOL_BOOKING_CONFIRMED,
    CARPOOL_BOOKING_CANCELLED,
    CARPOOL_TRIP_CANCELLED,
    CARPOOL_DEPARTURE_SOON
}
