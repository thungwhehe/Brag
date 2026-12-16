package com.example.Brag.ride;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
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
import com.example.Brag.common.web.PageResponse;
import com.example.Brag.dispatch.RideStatus;
import com.example.Brag.ride.dto.RideResponse;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import com.example.Brag.user.VehicleType;
import java.math.BigDecimal;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;

/** Kiểm tra API đặt chuyến qua HTTP thật (MockMvc): phân quyền, validate và mã trạng thái. */
@WebMvcTest(controllers = RideController.class)
@Import({SecurityConfig.class, JwtService.class, SecurityErrorWriter.class})
class RideControllerTest {

    private static final String CREATE_BODY = """
            {"pickup":{"lat":21.005,"lng":105.843,"address":"Cổng Parabol"},
             "dropoff":{"lat":21.0288,"lng":105.8522,"address":"Hồ Hoàn Kiếm"},
             "vehicleType":"CAR_4"}
            """;

    @Autowired
    private MockMvc mvc;

    @Autowired
    private JwtService jwtService;

    @MockitoBean
    private UserRepository userRepository;

    @MockitoBean
    private RideService rideService;

    @Test
    void passenger_createsRide_returns201() throws Exception {
        givenUser(2L, Role.PASSENGER);
        when(rideService.createRide(eq(2L), any())).thenReturn(sampleResponse(RideStatus.SEARCHING));

        mvc.perform(post("/api/v1/rides")
                        .header(HttpHeaders.AUTHORIZATION, bearer(2L, Role.PASSENGER))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(CREATE_BODY))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").value(101))
                .andExpect(jsonPath("$.status").value("SEARCHING"))
                .andExpect(jsonPath("$.fare").value(38000))
                .andExpect(jsonPath("$.currency").value("VND"));

        verify(rideService).createRide(eq(2L), any());
    }

    @Test
    void estimate_returnsContractFields() throws Exception {
        givenUser(2L, Role.PASSENGER);
        when(rideService.estimate(any())).thenReturn(new FareCalculator.FareEstimate(
                2.81, VehicleType.CAR_4, 12_000L, 9_000L, 1.0, 38_000L, "VND"));

        mvc.perform(post("/api/v1/rides/estimate")
                        .header(HttpHeaders.AUTHORIZATION, bearer(2L, Role.PASSENGER))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"pickup":{"lat":21.005,"lng":105.843},
                                 "dropoff":{"lat":21.0288,"lng":105.8522},
                                 "vehicleType":"CAR_4"}
                                """))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.distanceKm").value(2.81))
                .andExpect(jsonPath("$.estimatedFare").value(38000))
                .andExpect(jsonPath("$.surgeMultiplier").value(1.0));
    }

    @Test
    void driver_cannotCreateRide_returns403() throws Exception {
        givenUser(5L, Role.DRIVER);

        mvc.perform(post("/api/v1/rides")
                        .header(HttpHeaders.AUTHORIZATION, bearer(5L, Role.DRIVER))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(CREATE_BODY))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("FORBIDDEN"));

        verifyNoInteractions(rideService);
    }

    @Test
    void invalidLatitude_returns400WithFieldDetail() throws Exception {
        givenUser(2L, Role.PASSENGER);

        mvc.perform(post("/api/v1/rides/estimate")
                        .header(HttpHeaders.AUTHORIZATION, bearer(2L, Role.PASSENGER))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"pickup":{"lat":91,"lng":105.843},
                                 "dropoff":{"lat":21.0288,"lng":105.8522},
                                 "vehicleType":"CAR_4"}
                                """))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"))
                .andExpect(jsonPath("$.details[0].field").value("pickup.lat"));

        verifyNoInteractions(rideService);
    }

    @Test
    void cancel_returnsCancelledRide() throws Exception {
        givenUser(2L, Role.PASSENGER);
        when(rideService.cancelRide(eq(2L), eq(101L), any()))
                .thenReturn(sampleResponse(RideStatus.CANCELLED));

        mvc.perform(post("/api/v1/rides/101/cancel")
                        .header(HttpHeaders.AUTHORIZATION, bearer(2L, Role.PASSENGER))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"reason\":\"CHANGED_MIND\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("CANCELLED"));

        verify(rideService).cancelRide(eq(2L), eq(101L), any());
    }

    @Test
    void history_returnsPassengerPage() throws Exception {
        givenUser(2L, Role.PASSENGER);
        when(rideService.getHistory(2L, 0, 10)).thenReturn(
                new PageResponse<>(List.of(sampleResponse(RideStatus.COMPLETED)), 0, 10, 1, 1));

        mvc.perform(get("/api/v1/rides/history?page=0&size=10")
                        .header(HttpHeaders.AUTHORIZATION, bearer(2L, Role.PASSENGER)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content.length()").value(1))
                .andExpect(jsonPath("$.content[0].id").value(101))
                .andExpect(jsonPath("$.page").value(0))
                .andExpect(jsonPath("$.totalElements").value(1));

        verify(rideService).getHistory(2L, 0, 10);
    }

    @Test
    void current_withoutActiveRide_returns204() throws Exception {
        givenUser(2L, Role.PASSENGER);
        when(rideService.currentRide(2L)).thenReturn(Optional.empty());

        mvc.perform(get("/api/v1/rides/current")
                        .header(HttpHeaders.AUTHORIZATION, bearer(2L, Role.PASSENGER)))
                .andExpect(status().isNoContent());
    }

    @Test
    void withoutToken_returns401Unauthorized() throws Exception {
        mvc.perform(post("/api/v1/rides")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(CREATE_BODY))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("UNAUTHORIZED"));

        verifyNoInteractions(rideService);
    }

    private void givenUser(Long id, Role role) {
        User user = new User("u" + id + "@brag.local", "hash", "Người dùng " + id, "0900000000", role);
        user.setId(id);
        when(userRepository.findById(id)).thenReturn(Optional.of(user));
    }

    private String bearer(Long userId, Role role) {
        return "Bearer " + jwtService.issue(userId, role);
    }

    private static RideResponse sampleResponse(RideStatus status) {
        return new RideResponse(
                101L,
                status,
                new RideResponse.Person(2L, "Nguyễn Văn Khách", "0900000002"),
                null,
                new RideResponse.Point(21.005, 105.843, "Cổng Parabol"),
                new RideResponse.Point(21.0288, 105.8522, "Hồ Hoàn Kiếm"),
                new BigDecimal("2.81"),
                new BigDecimal("1.0"),
                38_000L,
                "VND",
                3,
                Instant.parse("2026-11-03T02:15:00Z"),
                null, null, null, null, null, null, null, null);
    }
}
