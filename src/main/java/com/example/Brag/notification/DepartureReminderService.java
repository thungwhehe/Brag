package com.example.Brag.notification;

import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;

/**
 * Nhắc chuyến ghép sắp khởi hành, CARPOOL_DEPARTURE_SOON (FR-31): tài xế và mọi hành khách có đặt chỗ
 * CONFIRMED của chuyến OPEN hoặc FULL khởi hành trong {@link #WINDOW} tới. Mỗi người chỉ được nhắc một lần
 * cho mỗi chuyến (kiểm tra bảng notifications), nên chạy lại nhiều lần không gửi trùng.
 *
 * <p>{@link DepartureReminderScheduler} gọi định kỳ; test gọi thẳng {@link #sendDueReminders(Instant)}.
 */
@Service
public class DepartureReminderService {

    static final Duration WINDOW = Duration.ofMinutes(30);
    private static final Logger log = LoggerFactory.getLogger(DepartureReminderService.class);

    /** Người cần nhắc: tài xế (ref = chuyến) và hành khách CONFIRMED (ref = đặt chỗ), chưa từng được nhắc. */
    private static final String DUE_RECIPIENTS = """
            SELECT * FROM (
                SELECT t.driver_id AS user_id, 'CARPOOL_TRIP' AS ref_type, t.id AS ref_id,
                       t.origin_text, t.destination_text, t.departure_time, NULL AS pickup_text,
                       (SELECT count(*) FROM carpool_bookings b
                         WHERE b.trip_id = t.id AND b.status = 'CONFIRMED') AS passengers
                FROM carpool_trips t
                WHERE t.status IN ('OPEN', 'FULL') AND t.departure_time > ? AND t.departure_time <= ?
                UNION ALL
                SELECT b.passenger_id, 'CARPOOL_BOOKING', b.id,
                       t.origin_text, t.destination_text, t.departure_time, b.pickup_text, 0
                FROM carpool_bookings b
                JOIN carpool_trips t ON t.id = b.trip_id
                WHERE b.status = 'CONFIRMED' AND t.status IN ('OPEN', 'FULL')
                  AND t.departure_time > ? AND t.departure_time <= ?
            ) due
            WHERE NOT EXISTS (
                SELECT 1 FROM notifications n
                WHERE n.user_id = due.user_id AND n.type = 'CARPOOL_DEPARTURE_SOON'
                  AND n.ref_type = due.ref_type AND n.ref_id = due.ref_id)
            ORDER BY due.departure_time, due.ref_id
            """;

    private record Recipient(long userId, NotificationRefType refType, long refId, String origin,
                             String destination, Instant departure, String pickup, long passengers) { }

    private final JdbcTemplate jdbc;
    private final NotificationService notifications;

    public DepartureReminderService(JdbcTemplate jdbc, NotificationService notifications) {
        this.jdbc = jdbc;
        this.notifications = notifications;
    }

    /** Gửi nhắc cho các chuyến khởi hành trong khoảng (now, now + 30 phút]. Trả số thông báo đã tạo. */
    public int sendDueReminders(Instant now) {
        Timestamp from = Timestamp.from(now);
        Timestamp to = Timestamp.from(now.plus(WINDOW));
        List<Recipient> recipients = jdbc.query(DUE_RECIPIENTS, (rs, i) -> new Recipient(
                rs.getLong("user_id"),
                NotificationRefType.valueOf(rs.getString("ref_type")),
                rs.getLong("ref_id"),
                rs.getString("origin_text"),
                rs.getString("destination_text"),
                rs.getTimestamp("departure_time").toInstant(),
                rs.getString("pickup_text"),
                rs.getLong("passengers")), from, to, from, to);

        int sent = 0;
        for (Recipient r : recipients) {
            try {
                notifications.notify(r.userId(), NotificationType.CARPOOL_DEPARTURE_SOON, "Chuyến ghép sắp khởi hành",
                        body(r), r.refType(), r.refId());
                sent++;
            } catch (RuntimeException e) {
                log.warn("Không gửi được nhắc khởi hành cho user {} ({} {})", r.userId(), r.refType(), r.refId(), e);
            }
        }
        return sent;
    }

    private static String body(Recipient r) {
        String route = NotificationEventListener.tripRoute(r.origin(), r.destination(), r.departure());
        if (r.refType() == NotificationRefType.CARPOOL_TRIP) {
            return "Chuyến " + route + " có " + r.passengers() + " khách đã đặt chỗ.";
        }
        return "Chuyến " + route + ". Điểm đón của bạn: " + r.pickup() + ".";
    }
}
