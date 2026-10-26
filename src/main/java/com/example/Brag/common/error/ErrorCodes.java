package com.example.Brag.common.error;

/**
 * Mã lỗi dùng chung giữa Backend và Flutter.
 * Danh sách này khớp bảng mã lỗi trong mô tả Postman Collection (docs/contracts/postman).
 * Thêm mã mới thì cập nhật cả bảng đó trong cùng Merge Request.
 */
public final class ErrorCodes {

    private ErrorCodes() {
    }

    // 400
    public static final String VALIDATION_ERROR = "VALIDATION_ERROR";
    // 401
    public static final String BAD_CREDENTIALS = "BAD_CREDENTIALS";
    public static final String UNAUTHORIZED = "UNAUTHORIZED";
    // 403
    public static final String ACCOUNT_LOCKED = "ACCOUNT_LOCKED";
    public static final String FORBIDDEN = "FORBIDDEN";
    // 404
    public static final String NOT_FOUND = "NOT_FOUND";
    // 405
    public static final String METHOD_NOT_ALLOWED = "METHOD_NOT_ALLOWED";
    // 409
    public static final String EMAIL_ALREADY_EXISTS = "EMAIL_ALREADY_EXISTS";
    public static final String PLATE_ALREADY_EXISTS = "PLATE_ALREADY_EXISTS";
    public static final String DRIVER_NOT_APPROVED = "DRIVER_NOT_APPROVED";
    public static final String USER_HAS_ACTIVE_RIDE = "USER_HAS_ACTIVE_RIDE";
    public static final String ACTIVE_RIDE_EXISTS = "ACTIVE_RIDE_EXISTS";
    public static final String OFFER_NOT_ACTIVE = "OFFER_NOT_ACTIVE";
    public static final String INVALID_STATE_TRANSITION = "INVALID_STATE_TRANSITION";
    public static final String TRIP_NOT_OPEN = "TRIP_NOT_OPEN";
    public static final String TRIP_DEPARTED = "TRIP_DEPARTED";
    public static final String NOT_ENOUGH_SEATS = "NOT_ENOUGH_SEATS";
    public static final String ALREADY_BOOKED = "ALREADY_BOOKED";
    public static final String INSUFFICIENT_BALANCE = "INSUFFICIENT_BALANCE";
    // 429
    public static final String RATE_LIMITED = "RATE_LIMITED";
    // 500
    public static final String INTERNAL_ERROR = "INTERNAL_ERROR";
}
