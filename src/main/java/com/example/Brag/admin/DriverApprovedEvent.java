package com.example.Brag.admin;

/**
 * Admin vừa duyệt một tài xế (UC-03, FR-13). Phát trong giao dịch duyệt; người nghe dùng
 * {@code @TransactionalEventListener} ở AFTER_COMMIT để không báo cho lần duyệt bị rollback.
 */
public record DriverApprovedEvent(Long driverId) { }
