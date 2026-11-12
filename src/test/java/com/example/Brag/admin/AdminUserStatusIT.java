package com.example.Brag.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.support.IntegrationTestBase;
import com.example.Brag.user.DriverProfile;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

/**
 * PATCH /api/v1/admin/users/{id}/status (UC-04, FR-14) với PostgreSQL thật.
 * Chạy bằng {@code ./gradlew integrationTest} (cần Docker, xem {@link IntegrationTestBase}).
 */
class AdminUserStatusIT extends IntegrationTestBase {

    @Autowired
    private JdbcTemplate jdbc;

    private TestUser admin;

    @BeforeEach
    void setUp() {
        admin = createAdmin();
    }

    @Test
    void lockPassenger_oldTokenRejectedImmediately_thenUnlockRestoresAccess() throws Exception {
        TestUser passenger = createPassenger();

        mvc.perform(withAuth(setStatus(passenger.id(), false), admin))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(passenger.id()))
                .andExpect(jsonPath("$.role").value("PASSENGER"))
                .andExpect(jsonPath("$.active").value(false))
                .andExpect(jsonPath("$.driverProfile").doesNotExist());

        mvc.perform(withAuth(get("/api/v1/users/me"), passenger))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("ACCOUNT_LOCKED"));

        mvc.perform(withAuth(setStatus(passenger.id(), true), admin))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.active").value(true));

        mvc.perform(withAuth(get("/api/v1/users/me"), passenger))
                .andExpect(status().isOk());
    }

    @Test
    void lockOnlineDriver_goesOffline() throws Exception {
        TestUser driver = createDriver();
        DriverProfile profile = driverProfileRepository.findById(driver.id()).orElseThrow();
        profile.setOnline(true);
        driverProfileRepository.saveAndFlush(profile);

        mvc.perform(withAuth(setStatus(driver.id(), false), admin))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.active").value(false))
                .andExpect(jsonPath("$.driverProfile.online").value(false));

        assertThat(driverProfileRepository.findById(driver.id()).orElseThrow().isOnline()).isFalse();
    }

    @Test
    void lockDriverWithAcceptedRide_returns409() throws Exception {
        TestUser driver = createDriver();
        TestUser passenger = createPassenger();
        jdbc.update("""
                INSERT INTO rides (passenger_id, driver_id, pickup_lat, pickup_lng, dropoff_lat, dropoff_lng,
                                   distance_km, fare, status, accepted_at)
                VALUES (?, ?, 21.005, 105.843, 21.03, 105.85, 3.2, 26000, 'ACCEPTED', now())
                """, passenger.id(), driver.id());

        mvc.perform(withAuth(setStatus(driver.id(), false), admin))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("USER_HAS_ACTIVE_RIDE"));

        assertThat(userRepository.findById(driver.id()).orElseThrow().isActive()).isTrue();
    }

    @Test
    void adminLocksSelf_returns403() throws Exception {
        mvc.perform(withAuth(setStatus(admin.id(), false), admin))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("FORBIDDEN"));
    }

    @Test
    void unknownUser_returns404() throws Exception {
        mvc.perform(withAuth(setStatus(999_999_999L, false), admin))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.code").value("NOT_FOUND"));
    }

    @Test
    void missingActive_returns400() throws Exception {
        mvc.perform(withAuth(patch("/api/v1/admin/users/{id}/status", admin.id())
                        .contentType(MediaType.APPLICATION_JSON).content("{}"), admin))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"))
                .andExpect(jsonPath("$.details[0].field").value("active"));
    }

    @Test
    void passengerCallsAdminApi_returns403() throws Exception {
        TestUser passenger = createPassenger();

        mvc.perform(withAuth(setStatus(admin.id(), false), passenger))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("FORBIDDEN"));
    }

    private static MockHttpServletRequestBuilder setStatus(Long userId, boolean active) {
        return patch("/api/v1/admin/users/{id}/status", userId)
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"active\":" + active + "}");
    }
}
