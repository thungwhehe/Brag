package com.example.Brag.ride;

import com.example.Brag.dispatch.RideStatus;

/**
 * Chuyến vừa đổi trạng thái (nhận cuốc, tới điểm đón, bắt đầu, hoàn thành, hủy, hết tài xế).
 * Phát trong giao dịch đổi trạng thái; người nghe dùng {@code @TransactionalEventListener} ở AFTER_COMMIT,
 * nên lần đổi bị rollback không sinh thông báo.
 *
 * @param driverId     null khi chuyến chưa có tài xế
 * @param cancelReason lý do hủy khi {@code status} là CANCELLED: lý do hành khách chọn,
 *                     hoặc {@link #NO_DRIVER} khi Cascade Dispatch hết ứng viên
 */
public record RideStatusChangedEvent(Long rideId, Long passengerId, Long driverId, RideStatus status,
                                     String cancelReason) {

    public static final String NO_DRIVER = "NO_DRIVER";

    public static RideStatusChangedEvent of(Ride ride, String cancelReason) {
        return new RideStatusChangedEvent(ride.getId(), ride.getPassenger().getId(),
                ride.getDriver() == null ? null : ride.getDriver().getId(), ride.getStatus(), cancelReason);
    }
}
