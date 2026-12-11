package com.example.Brag.notification;

import com.example.Brag.ride.Ride;
import com.example.Brag.ride.RideRepository;
import com.example.Brag.ride.RideStatusChangedEvent;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.DriverProfileRepository;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import java.text.NumberFormat;
import java.util.Locale;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;
import org.springframework.transaction.event.TransactionalEventListener;

/**
 * Thông báo theo vòng đời chuyến xe (FR-30): nghe {@link RideStatusChangedEvent} ở AFTER_COMMIT.
 *
 * <ul>
 *   <li>ACCEPTED → hành khách: RIDE_ACCEPTED (tên tài xế, biển số)</li>
 *   <li>ARRIVED → hành khách: RIDE_DRIVER_ARRIVED</li>
 *   <li>COMPLETED → hành khách: RIDE_COMPLETED (cước)</li>
 *   <li>CANCELLED do hành khách, khi đã có tài xế → tài xế: RIDE_CANCELLED</li>
 *   <li>CANCELLED vì hết ứng viên → hành khách: RIDE_NO_DRIVER</li>
 * </ul>
 * IN_PROGRESS không báo: tài xế vừa đón khách, hai bên đang ở cạnh nhau.
 */
@Component
class RideNotificationListener {

    private static final Logger log = LoggerFactory.getLogger(RideNotificationListener.class);

    private final NotificationService notifications;
    private final RideRepository rides;
    private final DriverProfileRepository driverProfiles;
    private final UserRepository users;

    RideNotificationListener(NotificationService notifications, RideRepository rides,
                             DriverProfileRepository driverProfiles, UserRepository users) {
        this.notifications = notifications;
        this.rides = rides;
        this.driverProfiles = driverProfiles;
        this.users = users;
    }

    @TransactionalEventListener
    public void onRideStatusChanged(RideStatusChangedEvent event) {
        try {
            switch (event.status()) {
                case ACCEPTED -> notifyPassenger(event, NotificationType.RIDE_ACCEPTED,
                        "Tài xế đã nhận chuyến", driverLabel(event.driverId()) + " đang tới điểm đón.");
                case ARRIVED -> notifyPassenger(event, NotificationType.RIDE_DRIVER_ARRIVED,
                        "Tài xế đã tới điểm đón", driverLabel(event.driverId()) + " đang chờ bạn"
                                + pickupSuffix(event.rideId()) + ".");
                case COMPLETED -> notifyPassenger(event, NotificationType.RIDE_COMPLETED,
                        "Chuyến đi đã hoàn thành", "Cước chuyến đi: " + fare(event.rideId())
                                + ". Cảm ơn bạn đã đi cùng Brag.");
                case CANCELLED -> onCancelled(event);
                default -> { }
            }
        } catch (RuntimeException e) {
            log.warn("Không tạo được thông báo {} cho chuyến {}", event.status(), event.rideId(), e);
        }
    }

    private void onCancelled(RideStatusChangedEvent event) {
        if (RideStatusChangedEvent.NO_DRIVER.equals(event.cancelReason())) {
            notifyPassenger(event, NotificationType.RIDE_NO_DRIVER, "Không tìm thấy tài xế",
                    "Hiện chưa có tài xế nào gần bạn nhận chuyến. Bạn hãy đặt lại sau ít phút.");
        } else if (event.driverId() != null) {
            notifications.notify(event.driverId(), NotificationType.RIDE_CANCELLED, "Khách đã hủy chuyến",
                    "Hành khách đã hủy chuyến" + pickupSuffix(event.rideId()) + ". Bạn có thể nhận cuốc mới.",
                    NotificationRefType.RIDE, event.rideId());
        }
    }

    private void notifyPassenger(RideStatusChangedEvent event, NotificationType type, String title, String body) {
        notifications.notify(event.passengerId(), type, title, body, NotificationRefType.RIDE, event.rideId());
    }

    /** "Tài xế Phạm Tài Một (29A-111.11)". */
    private String driverLabel(Long driverId) {
        if (driverId == null) {
            return "Tài xế";
        }
        String name = users.findById(driverId).map(User::getFullName).orElse(null);
        String plate = driverProfiles.findById(driverId).map(DriverProfile::getVehiclePlate).orElse(null);
        String label = name == null ? "Tài xế" : "Tài xế " + name;
        return plate == null ? label : label + " (" + plate + ")";
    }

    /** " tại Cổng Parabol" khi chuyến có địa chỉ đón, ngược lại chuỗi rỗng. */
    private String pickupSuffix(Long rideId) {
        return rides.findById(rideId).map(Ride::getPickupAddress)
                .filter(address -> !address.isBlank())
                .map(address -> " tại " + address)
                .orElse("");
    }

    /** "38.000đ". */
    private String fare(Long rideId) {
        return rides.findById(rideId).map(Ride::getFare).map(RideNotificationListener::vnd).orElse("đã thanh toán");
    }

    static String vnd(long amount) {
        return NumberFormat.getIntegerInstance(Locale.forLanguageTag("vi-VN")).format(amount) + "đ";
    }
}
