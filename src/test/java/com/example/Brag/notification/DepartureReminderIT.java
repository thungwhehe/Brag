package com.example.Brag.notification;

import static org.assertj.core.api.Assertions.assertThat;

import com.example.Brag.carpool.CarpoolBooking;
import com.example.Brag.carpool.CarpoolBookingRepository;
import com.example.Brag.carpool.CarpoolTrip;
import com.example.Brag.carpool.CarpoolTripRepository;
import com.example.Brag.support.IntegrationTestBase;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * CARPOOL_DEPARTURE_SOON (FR-31). Gọi service trực tiếp với một mốc "bây giờ" ở năm 2035 để không đụng
 * chuyến ghép của IT khác (chúng khởi hành trước 2031).
 */
class DepartureReminderIT extends IntegrationTestBase {

    private static final Instant NOW = Instant.parse("2035-06-01T01:00:00Z");

    @Autowired private DepartureReminderService reminders;
    @Autowired private CarpoolTripRepository trips;
    @Autowired private CarpoolBookingRepository bookings;
    @Autowired private JdbcTemplate jdbc;

    @Test
    void remindsDriverAndConfirmedPassengersOnce() {
        TestUser driver = createDriver();
        TestUser passenger = createPassenger();
        TestUser cancelledPassenger = createPassenger();
        // 08:20 giờ Việt Nam ngày 01/06
        CarpoolTrip soon = trip(driver, NOW.plus(Duration.ofMinutes(20)));
        CarpoolBooking booking = bookings.save(new CarpoolBooking(soon, passenger.id(), (short) 2,
                "Cổng Parabol", 21.0047, 105.8427));
        CarpoolBooking cancelled = bookings.save(new CarpoolBooking(soon, cancelledPassenger.id(), (short) 1,
                "Thư viện", 21.0042, 105.8461));
        jdbc.update("UPDATE carpool_bookings SET status = 'CANCELLED', cancelled_at = now() WHERE id = ?",
                cancelled.getId());

        assertThat(reminders.sendDueReminders(NOW)).isEqualTo(2);
        assertThat(reminders.sendDueReminders(NOW.plus(Duration.ofMinutes(5)))).isZero();

        assertThat(reminderOf(driver)).containsEntry("ref_type", "CARPOOL_TRIP")
                .containsEntry("ref_id", soon.getId())
                .containsEntry("body", "Chuyến Bách khoa → Nội Bài lúc 08:20 01/06 có 1 khách đã đặt chỗ.");
        assertThat(reminderOf(passenger)).containsEntry("ref_type", "CARPOOL_BOOKING")
                .containsEntry("ref_id", booking.getId())
                .containsEntry("body", "Chuyến Bách khoa → Nội Bài lúc 08:20 01/06. Điểm đón của bạn: Cổng Parabol.");
        assertThat(countFor(cancelledPassenger)).isZero();
    }

    @Test
    void skipsTripsOutsideWindowOrNotRunning() {
        TestUser farDriver = createDriver();
        TestUser pastDriver = createDriver();
        TestUser cancelledDriver = createDriver();
        trip(farDriver, NOW.plus(Duration.ofHours(2)));
        trip(pastDriver, NOW.minus(Duration.ofMinutes(1)));
        CarpoolTrip cancelledTrip = trip(cancelledDriver, NOW.plus(Duration.ofMinutes(10)));
        jdbc.update("UPDATE carpool_trips SET status = 'CANCELLED', cancelled_at = now() WHERE id = ?",
                cancelledTrip.getId());

        reminders.sendDueReminders(NOW);

        assertThat(countFor(farDriver)).isZero();
        assertThat(countFor(pastDriver)).isZero();
        assertThat(countFor(cancelledDriver)).isZero();
    }

    private CarpoolTrip trip(TestUser driver, Instant departure) {
        return trips.save(new CarpoolTrip(driver.id(), "Bách khoa", 21.005, 105.843,
                "Nội Bài", 21.2212, 105.8072, departure, (short) 3, 120_000));
    }

    private Map<String, Object> reminderOf(TestUser user) {
        List<Map<String, Object>> rows = jdbc.queryForList(
                "SELECT ref_type, ref_id, body FROM notifications WHERE user_id = ? AND type = 'CARPOOL_DEPARTURE_SOON'",
                user.id());
        assertThat(rows).hasSize(1);
        return rows.get(0);
    }

    private int countFor(TestUser user) {
        return jdbc.queryForObject("SELECT count(*) FROM notifications WHERE user_id = ?", Integer.class, user.id());
    }
}
