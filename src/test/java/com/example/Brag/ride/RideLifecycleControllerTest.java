package com.example.Brag.ride;

import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.auth.security.JwtService;
import com.example.Brag.auth.security.SecurityConfig;
import com.example.Brag.auth.security.SecurityErrorWriter;
import com.example.Brag.dispatch.RideStatus;
import com.example.Brag.ride.dto.DriverLocationResponse;
import com.example.Brag.ride.dto.RideResponse;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import java.math.BigDecimal;
import java.time.Instant;
import java.util.Optional;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.http.HttpHeaders;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;

/** Phân quyền và mã HTTP cho arrive/start/complete và driver-location. */
@WebMvcTest(controllers = RideController.class)
@Import({SecurityConfig.class, JwtService.class, SecurityErrorWriter.class})
class RideLifecycleControllerTest {

    @Autowired
    private MockMvc mvc;

    @Autowired
    private JwtService jwtService;

    @MockitoBean
    private UserRepository userRepository;

    @MockitoBean
    private RideService rideService;

    @Test
    void driver_arrive_returns200() throws Exception {
        givenUser(5L, Role.DRIVER);
        when(rideService.driverArrive(5L, 101L)).thenReturn(sampleRide(RideStatus.ARRIVED));

        mvc.perform(post("/api/v1/rides/101/arrive")
                        .header(HttpHeaders.AUTHORIZATION, bearer(5L, Role.DRIVER)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("ARRIVED"));

        verify(rideService).driverArrive(5L, 101L);
    }

    @Test
    void passenger_arrive_returns403() throws Exception {
        givenUser(2L, Role.PASSENGER);

        mvc.perform(post("/api/v1/rides/101/arrive")
                        .header(HttpHeaders.AUTHORIZATION, bearer(2L, Role.PASSENGER)))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("FORBIDDEN"));

        verifyNoInteractions(rideService);
    }

    @Test
    void withoutToken_arrive_returns401() throws Exception {
        mvc.perform(post("/api/v1/rides/101/arrive"))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("UNAUTHORIZED"));

        verifyNoInteractions(rideService);
    }

    @Test
    void driverLocation_returns200() throws Exception {
        givenUser(2L, Role.PASSENGER);
        when(rideService.getDriverLocation(2L, Role.PASSENGER, 101L)).thenReturn(
                new DriverLocationResponse(101L, 5L, 21.006, 105.844,
                        Instant.parse("2026-11-03T02:15:00Z"), false));

        mvc.perform(get("/api/v1/rides/101/driver-location")
                        .header(HttpHeaders.AUTHORIZATION, bearer(2L, Role.PASSENGER)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.rideId").value(101))
                .andExpect(jsonPath("$.driverId").value(5))
                .andExpect(jsonPath("$.lat").value(21.006))
                .andExpect(jsonPath("$.stale").value(false));
    }

    private void givenUser(Long id, Role role) {
        User user = new User("u" + id + "@brag.local", "hash", "Người dùng " + id, "0900000000", role);
        user.setId(id);
        when(userRepository.findById(id)).thenReturn(Optional.of(user));
    }

    private String bearer(Long userId, Role role) {
        return "Bearer " + jwtService.issue(userId, role);
    }

    private static RideResponse sampleRide(RideStatus status) {
        return new RideResponse(
                101L,
                status,
                new RideResponse.Person(2L, "Nguyễn Văn Khách", "0900000002"),
                new RideResponse.Driver(5L, "Phạm Tài Một", "0910000001", "29A-111.11",
                        com.example.Brag.user.VehicleType.CAR_4),
                new RideResponse.Point(21.005, 105.843, "Cổng Parabol"),
                new RideResponse.Point(21.0288, 105.8522, "Hồ Hoàn Kiếm"),
                new BigDecimal("2.81"),
                new BigDecimal("1.0"),
                38_000L,
                "VND",
                3,
                Instant.parse("2026-11-03T02:15:00Z"),
                Instant.parse("2026-11-03T02:15:09Z"),
                null, null, null, null, null, null, null);
    }
}
