package com.example.Brag.dispatch;

import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.auth.security.JwtService;
import com.example.Brag.auth.security.SecurityConfig;
import com.example.Brag.auth.security.SecurityErrorWriter;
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

@WebMvcTest(controllers = DispatchController.class)
@Import({SecurityConfig.class, JwtService.class, SecurityErrorWriter.class})
class DispatchControllerTest {

    @Autowired private MockMvc mvc;
    @Autowired private JwtService jwtService;
    @MockitoBean private UserRepository userRepository;
    @MockitoBean private DispatchService dispatchService;

    @Test
    void accept_returns200AndRideResponse() throws Exception {
        givenUser(5L, Role.DRIVER);
        when(dispatchService.acceptRide(5L, 101L)).thenReturn(sampleRide());

        mvc.perform(post("/api/v1/rides/101/accept")
                        .header(HttpHeaders.AUTHORIZATION, bearer(5L, Role.DRIVER)))
                .andExpect(status().isOk());

        verify(dispatchService).acceptRide(5L, 101L);
    }

    @Test
    void reject_returns204() throws Exception {
        givenUser(5L, Role.DRIVER);

        mvc.perform(post("/api/v1/rides/101/reject")
                        .header(HttpHeaders.AUTHORIZATION, bearer(5L, Role.DRIVER)))
                .andExpect(status().isNoContent());

        verify(dispatchService).rejectRide(5L, 101L);
    }

    private void givenUser(Long id, Role role) {
        User user = new User("driver@brag.local", "hash", "Driver", "0900000000", role);
        user.setId(id);
        when(userRepository.findById(id)).thenReturn(Optional.of(user));
    }

    private String bearer(Long id, Role role) {
        return "Bearer " + jwtService.issue(id, role);
    }

    private static RideResponse sampleRide() {
        return new RideResponse(101L, RideStatus.ACCEPTED,
                new RideResponse.Person(2L, "Passenger", "0900000002"),
                new RideResponse.Driver(5L, "Driver", "0910000001", "29A-111.11",
                        com.example.Brag.user.VehicleType.CAR_4),
                new RideResponse.Point(21.005, 105.843, "Pickup"),
                new RideResponse.Point(21.0288, 105.8522, "Dropoff"),
                new BigDecimal("2.81"), new BigDecimal("1.0"), 38_000L, "VND", 3,
                Instant.parse("2026-11-03T02:15:00Z"), Instant.parse("2026-11-03T02:15:09Z"),
                null, null, null, null, null, null, null);
    }
}
