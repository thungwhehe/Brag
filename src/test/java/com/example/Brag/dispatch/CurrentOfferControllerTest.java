package com.example.Brag.dispatch;

import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.auth.security.JwtService;
import com.example.Brag.auth.security.SecurityConfig;
import com.example.Brag.auth.security.SecurityErrorWriter;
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

@WebMvcTest(controllers = CurrentOfferController.class)
@Import({SecurityConfig.class, JwtService.class, SecurityErrorWriter.class})
class CurrentOfferControllerTest {

    @Autowired private MockMvc mvc;
    @Autowired private JwtService jwtService;
    @MockitoBean private UserRepository userRepository;
    @MockitoBean private DispatchService dispatchService;

    @Test
    void currentOffer_returns200WithCountdownFromServerExpiry() throws Exception {
        givenDriver();
        when(dispatchService.getCurrentOffer(5L)).thenReturn(Optional.of(new CurrentOfferResponse(
                9001L, 101L,
                new CurrentOfferResponse.Point(21.005, 105.843, "Pickup"),
                new CurrentOfferResponse.Point(21.0288, 105.8522, "Dropoff"),
                new BigDecimal("0.06"), new BigDecimal("2.81"), 38_000L,
                new BigDecimal("1.0"), "VND", new CurrentOfferResponse.Passenger("Passenger"),
                Instant.parse("2026-11-03T02:15:02Z"), Instant.parse("2026-11-03T02:15:17Z"), 15)));

        mvc.perform(get("/api/v1/drivers/me/offers/current")
                        .header(HttpHeaders.AUTHORIZATION, bearer()))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.offerId").value(9001))
                .andExpect(jsonPath("$.rideId").value(101))
                .andExpect(jsonPath("$.expiresAt").value("2026-11-03T02:15:17Z"))
                .andExpect(jsonPath("$.ttlSeconds").value(15));
    }

    @Test
    void noCurrentOffer_returns204() throws Exception {
        givenDriver();
        when(dispatchService.getCurrentOffer(5L)).thenReturn(Optional.empty());

        mvc.perform(get("/api/v1/drivers/me/offers/current")
                        .header(HttpHeaders.AUTHORIZATION, bearer()))
                .andExpect(status().isNoContent());
    }

    private void givenDriver() {
        User driver = new User("driver@brag.local", "hash", "Driver", "0900000000", Role.DRIVER);
        driver.setId(5L);
        when(userRepository.findById(5L)).thenReturn(Optional.of(driver));
    }

    private String bearer() {
        return "Bearer " + jwtService.issue(5L, Role.DRIVER);
    }
}
