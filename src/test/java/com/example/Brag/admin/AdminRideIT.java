package com.example.Brag.admin;

import static org.hamcrest.Matchers.contains;
import static org.hamcrest.Matchers.nullValue;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.support.IntegrationTestBase;
import com.example.Brag.user.VehicleType;
import java.sql.Timestamp;
import java.time.Instant;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * GET /api/v1/admin/rides và /{id} với PostgreSQL thật (Postman 06, FR-16).
 * Chuyến được chèn thẳng bằng SQL vì API đặt chuyến (TV3) chưa có. Mỗi test dùng một ngày riêng
 * trong năm 2001 để không lẫn dữ liệu với IT khác dùng chung DB.
 */
class AdminRideIT extends IntegrationTestBase {

    @Autowired
    private JdbcTemplate jdbc;

    private TestUser admin;
    private TestUser passenger;
    private TestUser driver;

    @BeforeEach
    void setUp() {
        admin = createAdmin();
        passenger = createPassenger();
        driver = createDriver(VehicleType.CAR_7);
    }

    @Test
    void list_newestFirst_filtersByStatusAndVietnamDay() throws Exception {
        // 23:59:59 ngày 01/03 giờ VN, 00:00 ngày 02/03 giờ VN, 17:00 ngày 02/03 giờ VN
        long lastSecondOfDay1 = insertRide(passenger.id(), driver.id(), "COMPLETED", "2001-03-01T16:59:59Z");
        long firstSecondOfDay2 = insertRide(passenger.id(), null, "CANCELLED", "2001-03-01T17:00:00Z");
        long laterOnDay2 = insertRide(passenger.id(), driver.id(), "COMPLETED", "2001-03-02T10:00:00Z");

        mvc.perform(withAuth(get("/api/v1/admin/rides")
                        .param("from", "2001-03-02").param("to", "2001-03-02"), admin))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content[*].id").value(contains((int) laterOnDay2, (int) firstSecondOfDay2)))
                .andExpect(jsonPath("$.totalElements").value(2))
                .andExpect(jsonPath("$.content[0].driver.id").value(driver.id()))
                .andExpect(jsonPath("$.content[0].driver.vehicleType").value("CAR_7"))
                .andExpect(jsonPath("$.content[0].passenger.id").value(passenger.id()))
                .andExpect(jsonPath("$.content[0].pickup.address").value("Cổng Parabol"))
                .andExpect(jsonPath("$.content[0].distanceKm").value(2.81))
                .andExpect(jsonPath("$.content[0].surgeMultiplier").value(1.3))
                .andExpect(jsonPath("$.content[0].fare").value(49000))
                .andExpect(jsonPath("$.content[0].currency").value("VND"))
                .andExpect(jsonPath("$.content[0].createdAt").value("2001-03-02T10:00:00Z"))
                .andExpect(jsonPath("$.content[1].driver").value(nullValue()))
                .andExpect(jsonPath("$.content[1].cancelReason").value("CHANGED_MIND"));

        mvc.perform(withAuth(get("/api/v1/admin/rides").param("status", "COMPLETED")
                        .param("from", "2001-03-02").param("to", "2001-03-02"), admin))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content[*].id").value(contains((int) laterOnDay2)));

        mvc.perform(withAuth(get("/api/v1/admin/rides")
                        .param("from", "2001-03-01").param("to", "2001-03-01"), admin))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content[*].id").value(contains((int) lastSecondOfDay1)));
    }

    @Test
    void list_paginates() throws Exception {
        long older = insertRide(passenger.id(), driver.id(), "COMPLETED", "2001-04-01T01:00:00Z");
        long newer = insertRide(passenger.id(), driver.id(), "COMPLETED", "2001-04-01T02:00:00Z");

        mvc.perform(withAuth(get("/api/v1/admin/rides").param("from", "2001-04-01").param("to", "2001-04-01")
                        .param("page", "1").param("size", "1"), admin))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content[*].id").value(contains((int) older)))
                .andExpect(jsonPath("$.page").value(1))
                .andExpect(jsonPath("$.size").value(1))
                .andExpect(jsonPath("$.totalElements").value(2))
                .andExpect(jsonPath("$.totalPages").value(2));
        mvc.perform(withAuth(get("/api/v1/admin/rides").param("from", "2001-04-01").param("to", "2001-04-01")
                        .param("size", "1"), admin))
                .andExpect(jsonPath("$.content[*].id").value(contains((int) newer)));
    }

    @Test
    void detail_includesDispatchAttemptsInOfferOrder() throws Exception {
        TestUser firstInvited = createDriver();
        long rideId = insertRide(passenger.id(), driver.id(), "COMPLETED", "2001-05-01T02:15:00Z");
        long timeoutOffer = insertAttempt(rideId, firstInvited.id(), "TIMEOUT", "2001-05-01T02:15:02Z", null);
        long acceptedOffer = insertAttempt(rideId, driver.id(), "ACCEPTED", "2001-05-01T02:15:17Z",
                "2001-05-01T02:15:24Z");

        mvc.perform(withAuth(get("/api/v1/admin/rides/{id}", rideId), admin))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(rideId))
                .andExpect(jsonPath("$.status").value("COMPLETED"))
                .andExpect(jsonPath("$.ride").doesNotExist())
                .andExpect(jsonPath("$.driver.id").value(driver.id()))
                .andExpect(jsonPath("$.dispatchAttempts[*].offerId").value(contains((int) timeoutOffer, (int) acceptedOffer)))
                .andExpect(jsonPath("$.dispatchAttempts[0].driverId").value(firstInvited.id()))
                .andExpect(jsonPath("$.dispatchAttempts[0].driverName").value("Test DRIVER"))
                .andExpect(jsonPath("$.dispatchAttempts[0].result").value("TIMEOUT"))
                .andExpect(jsonPath("$.dispatchAttempts[0].respondedAt").value(nullValue()))
                .andExpect(jsonPath("$.dispatchAttempts[0].expiresAt").value("2001-05-01T02:15:17Z"))
                .andExpect(jsonPath("$.dispatchAttempts[1].result").value("ACCEPTED"))
                .andExpect(jsonPath("$.dispatchAttempts[1].respondedAt").value("2001-05-01T02:15:24Z"))
                .andExpect(jsonPath("$.dispatchAttempts[1].radiusKm").value(3))
                .andExpect(jsonPath("$.dispatchAttempts[1].distanceKm").value(0.06))
                .andExpect(jsonPath("$.dispatchAttempts[1].score").value(0.26));
    }

    @Test
    void detail_rideWithoutAttempts_returnsEmptyList() throws Exception {
        long rideId = insertRide(passenger.id(), null, "CANCELLED", "2001-06-01T02:00:00Z");

        mvc.perform(withAuth(get("/api/v1/admin/rides/{id}", rideId), admin))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.driver").value(nullValue()))
                .andExpect(jsonPath("$.dispatchAttempts").isEmpty());
    }

    @Test
    void detail_unknownRide_returns404() throws Exception {
        mvc.perform(withAuth(get("/api/v1/admin/rides/{id}", 999_999_999L), admin))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.code").value("NOT_FOUND"))
                .andExpect(jsonPath("$.message").value("Không tìm thấy chuyến"));
    }

    @Test
    void invalidFilters_return400() throws Exception {
        mvc.perform(withAuth(get("/api/v1/admin/rides").param("from", "2001-03-02").param("to", "2001-03-01"), admin))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"));
        mvc.perform(withAuth(get("/api/v1/admin/rides").param("status", "FLYING"), admin))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.details[0].field").value("status"));
        mvc.perform(withAuth(get("/api/v1/admin/rides").param("from", "01/03/2001"), admin))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.details[0].field").value("from"));
    }

    @Test
    void nonAdmin_isRejected() throws Exception {
        mvc.perform(withAuth(get("/api/v1/admin/rides"), passenger))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("FORBIDDEN"));
        mvc.perform(withAuth(get("/api/v1/admin/rides/{id}", 1L), driver))
                .andExpect(status().isForbidden());
        mvc.perform(get("/api/v1/admin/rides"))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("UNAUTHORIZED"));
    }

    /** Chuyến đã kết thúc (COMPLETED có tài xế, CANCELLED không có) nên không vướng index chuyến đang chạy. */
    private long insertRide(Long passengerId, Long driverId, String status, String createdAt) {
        Timestamp created = Timestamp.from(Instant.parse(createdAt));
        boolean completed = "COMPLETED".equals(status);
        return jdbc.queryForObject("""
                INSERT INTO rides (passenger_id, driver_id, pickup_lat, pickup_lng, pickup_address,
                                   dropoff_lat, dropoff_lng, dropoff_address, distance_km, surge_multiplier,
                                   fare, status, cancel_reason, created_at, accepted_at, completed_at, cancelled_at)
                VALUES (?, ?, 21.005, 105.843, 'Cổng Parabol', 21.0288, 105.8522, 'Hồ Hoàn Kiếm', 2.81, 1.3,
                        49000, ?, ?, ?, ?, ?, ?)
                RETURNING id
                """, Long.class, passengerId, driverId, status, completed ? null : "CHANGED_MIND", created,
                driverId == null ? null : created, completed ? created : null, completed ? null : created);
    }

    private long insertAttempt(long rideId, Long driverId, String result, String offeredAt, String respondedAt) {
        Instant offered = Instant.parse(offeredAt);
        return jdbc.queryForObject("""
                INSERT INTO ride_dispatch_attempts (ride_id, driver_id, radius_km, distance_km, score,
                                                    offered_at, expires_at, responded_at, result)
                VALUES (?, ?, 3, 0.06, 0.26, ?, ?, ?, ?)
                RETURNING id
                """, Long.class, rideId, driverId, Timestamp.from(offered), Timestamp.from(offered.plusSeconds(15)),
                respondedAt == null ? null : Timestamp.from(Instant.parse(respondedAt)), result);
    }
}
