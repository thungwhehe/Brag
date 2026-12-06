package com.example.Brag.dispatch;

/** Kết quả một lần mời tài xế trong bảng ride_dispatch_attempts. */
public enum DispatchAttemptResult {
    PENDING,
    ACCEPTED,
    REJECTED,
    TIMEOUT,
    CANCELLED
}
