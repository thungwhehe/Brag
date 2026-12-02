package com.example.Brag.notification;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.contains;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.carpool.CarpoolTrip;
import com.example.Brag.carpool.CarpoolTripRepository;
import com.example.Brag.support.IntegrationTestBase;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;

/** Thông báo và token FCM với PostgreSQL thật (Postman 08, FR-30, FR-31). */
class NotificationIT extends IntegrationTestBase {

    @Autowired
    private NotificationService notificationService;
    @Autowired
    private CarpoolTripRepository trips;
    @Autowired
    private JdbcTemplate jdbc;

    @Test
    void approvingDriver_createsDriverApprovedNotification_readFlow() throws Exception {
        TestUser admin = createAdmin();
        TestUser driver = createUnapprovedDriver();

        mvc.perform(withAuth(patch("/api/v1/admin/drivers/{id}/approval", driver.id())
                        .contentType(MediaType.APPLICATION_JSON).content("{\"approved\":true}"), admin))
                .andExpect(status().isOk());

        mvc.perform(withAuth(get("/api/v1/notifications"), driver))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.totalElements").value(1))
                .andExpect(jsonPath("$.content[0].type").value("DRIVER_APPROVED"))
                .andExpect(jsonPath("$.content[0].title").value("Tài khoản tài xế đã được duyệt"))
                .andExpect(jsonPath("$.content[0].refType").value("DRIVER_PROFILE"))
                .andExpect(jsonPath("$.content[0].refId").value(driver.id()))
                .andExpect(jsonPath("$.content[0].read").value(false));
        mvc.perform(withAuth(get("/api/v1/notifications/unread-count"), driver))
                .andExpect(jsonPath("$.count").value(1));

        Long id = jdbc.queryForObject("SELECT id FROM notifications WHERE user_id = ?", Long.class, driver.id());
        TestUser stranger = createPassenger();
        mvc.perform(withAuth(patch("/api/v1/notifications/{id}/read", id), stranger))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.code").value("NOT_FOUND"));
        mvc.perform(withAuth(patch("/api/v1/notifications/{id}/read", id), driver))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(id))
                .andExpect(jsonPath("$.read").value(true));
        mvc.perform(withAuth(get("/api/v1/notifications/unread-count"), driver))
                .andExpect(jsonPath("$.count").value(0));

        // Duyệt lại tài xế đã duyệt thì không báo thêm
        mvc.perform(withAuth(patch("/api/v1/admin/drivers/{id}/approval", driver.id())
                        .contentType(MediaType.APPLICATION_JSON).content("{\"approved\":true}"), admin))
                .andExpect(status().isOk());
        mvc.perform(withAuth(get("/api/v1/notifications"), driver))
                .andExpect(jsonPath("$.totalElements").value(1));
    }

    @Test
    void carpoolBooking_notifiesPassengerAndDriver() throws Exception {
        TestUser driver = createDriver();
        TestUser passenger = createPassenger();
        // 06:00 ngày 21/11/2030 giờ Việt Nam
        Instant departure = Instant.parse("2030-11-20T23:00:00Z");
        CarpoolTrip trip = trips.save(new CarpoolTrip(driver.id(), "Bách khoa", 21.005, 105.843,
                "Nội Bài", 21.2212, 105.8072, departure, (short) 3, 120_000));

        mvc.perform(withAuth(post("/api/v1/carpool/trips/{id}/bookings", trip.getId())
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"seats\":2,\"pickup\":{\"text\":\"Cổng Parabol\",\"lat\":21.0047,\"lng\":105.8427}}"),
                        passenger))
                .andExpect(status().isCreated());
        Long bookingId = jdbc.queryForObject("SELECT id FROM carpool_bookings WHERE trip_id = ?", Long.class,
                trip.getId());

        mvc.perform(withAuth(get("/api/v1/notifications"), passenger))
                .andExpect(jsonPath("$.content[0].type").value("CARPOOL_BOOKING_CONFIRMED"))
                .andExpect(jsonPath("$.content[0].title").value("Đặt chỗ thành công"))
                .andExpect(jsonPath("$.content[0].body")
                        .value("Bạn đã đặt 2 chỗ chuyến Bách khoa → Nội Bài lúc 06:00 21/11."))
                .andExpect(jsonPath("$.content[0].refType").value("CARPOOL_BOOKING"))
                .andExpect(jsonPath("$.content[0].refId").value(bookingId));
        mvc.perform(withAuth(get("/api/v1/notifications"), driver))
                .andExpect(jsonPath("$.content[0].title").value("Có khách đặt chỗ"))
                .andExpect(jsonPath("$.content[0].body")
                        .value("Test PASSENGER đã đặt 2 chỗ chuyến Bách khoa → Nội Bài lúc 06:00 21/11."))
                .andExpect(jsonPath("$.content[0].refType").value("CARPOOL_TRIP"))
                .andExpect(jsonPath("$.content[0].refId").value(trip.getId()));
    }

    @Test
    void list_newestFirst_unreadOnly_andReadAll() throws Exception {
        TestUser user = createPassenger();
        long first = notificationService.notify(user.id(), NotificationType.RIDE_ACCEPTED, "1", "một", null, null).id();
        long second = notificationService.notify(user.id(), NotificationType.RIDE_DRIVER_ARRIVED, "2", "hai", null, null).id();
        long third = notificationService.notify(user.id(), NotificationType.RIDE_COMPLETED, "3", "ba", null, null).id();
        // Cùng created_at thì id lớn hơn đứng trước; đặt giờ khác nhau để kiểm tra sắp xếp theo thời gian
        Instant now = Instant.now().truncatedTo(ChronoUnit.SECONDS);
        jdbc.update("UPDATE notifications SET created_at = ? WHERE id = ?", java.sql.Timestamp.from(now.minusSeconds(30)), third);
        jdbc.update("UPDATE notifications SET created_at = ? WHERE id = ?", java.sql.Timestamp.from(now.minusSeconds(10)), first);
        jdbc.update("UPDATE notifications SET created_at = ? WHERE id = ?", java.sql.Timestamp.from(now.minusSeconds(20)), second);

        mvc.perform(withAuth(get("/api/v1/notifications"), user))
                .andExpect(jsonPath("$.content[*].id").value(contains((int) first, (int) second, (int) third)));

        mvc.perform(withAuth(patch("/api/v1/notifications/{id}/read", second), user)).andExpect(status().isOk());
        mvc.perform(withAuth(get("/api/v1/notifications").param("unreadOnly", "true"), user))
                .andExpect(jsonPath("$.totalElements").value(2))
                .andExpect(jsonPath("$.content[*].id").value(contains((int) first, (int) third)));

        mvc.perform(withAuth(post("/api/v1/notifications/read-all"), user))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.updated").value(2));
        mvc.perform(withAuth(post("/api/v1/notifications/read-all"), user))
                .andExpect(jsonPath("$.updated").value(0));
        mvc.perform(withAuth(get("/api/v1/notifications/unread-count"), user))
                .andExpect(jsonPath("$.count").value(0));
    }

    @Test
    void fcmToken_registerMovesBetweenUsers_deleteIsIdempotent() throws Exception {
        TestUser first = createPassenger();
        TestUser second = createDriver();
        String token = "fcm-it-" + uniqueSuffix();

        mvc.perform(withAuth(put("/api/v1/devices/fcm-token").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"token\":\"" + token + "\",\"platform\":\"ANDROID\"}"), first))
                .andExpect(status().isNoContent());
        assertThat(ownerOf(token)).isEqualTo(first.id());

        // Đăng nhập tài khoản khác trên cùng máy: token chuyển sang người mới, không lỗi trùng
        mvc.perform(withAuth(put("/api/v1/devices/fcm-token").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"token\":\"" + token + "\"}"), second))
                .andExpect(status().isNoContent());
        assertThat(ownerOf(token)).isEqualTo(second.id());

        // Người cũ không xóa được token của người mới
        mvc.perform(withAuth(delete("/api/v1/devices/fcm-token").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"token\":\"" + token + "\"}"), first))
                .andExpect(status().isNoContent());
        assertThat(ownerOf(token)).isEqualTo(second.id());

        for (int i = 0; i < 2; i++) {
            mvc.perform(withAuth(delete("/api/v1/devices/fcm-token").contentType(MediaType.APPLICATION_JSON)
                            .content("{\"token\":\"" + token + "\"}"), second))
                    .andExpect(status().isNoContent());
        }
        assertThat(jdbc.queryForObject("SELECT count(*) FROM device_tokens WHERE fcm_token = ?", Integer.class, token))
                .isZero();
    }

    @Test
    void fcmToken_invalidBody_returns400() throws Exception {
        TestUser user = createPassenger();
        mvc.perform(withAuth(put("/api/v1/devices/fcm-token").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"token\":\"  \"}"), user))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.details[0].field").value("token"));
        mvc.perform(withAuth(put("/api/v1/devices/fcm-token").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"token\":\"abc\",\"platform\":\"IOS\"}"), user))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"));
    }

    private Long ownerOf(String token) {
        return jdbc.queryForObject("SELECT user_id FROM device_tokens WHERE fcm_token = ?", Long.class, token);
    }
}
