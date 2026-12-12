package com.example.Brag.notification;

import com.example.Brag.admin.DriverApprovedEvent;
import com.example.Brag.carpool.CarpoolBooking;
import com.example.Brag.carpool.CarpoolBookingConfirmedEvent;
import com.example.Brag.carpool.CarpoolBookingRepository;
import com.example.Brag.carpool.CarpoolTrip;
import com.example.Brag.carpool.CarpoolTripRepository;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import java.time.Instant;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;
import org.springframework.transaction.event.TransactionalEventListener;

/**
 * Đổi sự kiện nghiệp vụ thành thông báo (FR-30, FR-31).
 *
 * <p>Nghe ở AFTER_COMMIT: chỉ báo khi nghiệp vụ đã thành công. Mỗi thông báo được ghi trong giao dịch riêng
 * ({@link NotificationService#notify} dùng REQUIRES_NEW) vì giao dịch gốc đã commit. Lỗi ở đây chỉ ghi log,
 * không làm hỏng request gốc.
 *
 * <p>Thêm loại thông báo mới: module nghiệp vụ phát một record sự kiện qua {@code ApplicationEventPublisher},
 * rồi thêm một hàm nghe ở đây.
 */
@Component
class NotificationEventListener {

    private static final Logger log = LoggerFactory.getLogger(NotificationEventListener.class);
    /** Giờ hiển thị trong nội dung thông báo theo giờ Việt Nam, ví dụ "06:00 21/11". */
    static final DateTimeFormatter TIME_FORMAT =
            DateTimeFormatter.ofPattern("HH:mm dd/MM").withZone(ZoneId.of("Asia/Ho_Chi_Minh"));

    private final NotificationService notifications;
    private final CarpoolBookingRepository bookings;
    private final CarpoolTripRepository trips;
    private final UserRepository users;

    NotificationEventListener(NotificationService notifications, CarpoolBookingRepository bookings,
                              CarpoolTripRepository trips, UserRepository users) {
        this.notifications = notifications;
        this.bookings = bookings;
        this.trips = trips;
        this.users = users;
    }

    @TransactionalEventListener
    public void onDriverApproved(DriverApprovedEvent event) {
        try {
            notifications.notify(event.driverId(), NotificationType.DRIVER_APPROVED,
                    "Tài khoản tài xế đã được duyệt",
                    "Bạn có thể bật Sẵn sàng để bắt đầu nhận cuốc.",
                    NotificationRefType.DRIVER_PROFILE, event.driverId());
        } catch (RuntimeException e) {
            log.warn("Không tạo được thông báo DRIVER_APPROVED cho tài xế {}", event.driverId(), e);
        }
    }

    /** Báo cho hành khách (kèm push) và cho tài xế của chuyến. */
    @TransactionalEventListener
    public void onCarpoolBookingConfirmed(CarpoolBookingConfirmedEvent event) {
        try {
            CarpoolBooking booking = bookings.findById(event.bookingId()).orElse(null);
            CarpoolTrip trip = trips.findById(event.tripId()).orElse(null);
            if (booking == null || trip == null) {
                log.warn("Bỏ qua thông báo đặt chỗ {}: không tìm thấy booking hoặc chuyến", event.bookingId());
                return;
            }
            String route = tripRoute(trip.getOriginText(), trip.getDestinationText(), trip.getDepartureTime());

            notifications.notify(event.passengerId(), NotificationType.CARPOOL_BOOKING_CONFIRMED,
                    "Đặt chỗ thành công",
                    "Bạn đã đặt " + booking.getSeats() + " chỗ chuyến " + route + ".",
                    NotificationRefType.CARPOOL_BOOKING, event.bookingId());

            String passengerName = users.findById(event.passengerId()).map(User::getFullName).orElse("Hành khách");
            notifications.notify(event.driverId(), NotificationType.CARPOOL_BOOKING_CONFIRMED,
                    "Có khách đặt chỗ",
                    passengerName + " đã đặt " + booking.getSeats() + " chỗ chuyến " + route + ".",
                    NotificationRefType.CARPOOL_TRIP, event.tripId());
        } catch (RuntimeException e) {
            log.warn("Không tạo được thông báo đặt chỗ {}", event.bookingId(), e);
        }
    }

    /** "Đại học Bách khoa Hà Nội → Sân bay Nội Bài lúc 06:00 21/11". */
    static String tripRoute(String origin, String destination, Instant departure) {
        return origin + " → " + destination + " lúc " + TIME_FORMAT.format(departure);
    }
}
