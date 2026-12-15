package com.example.Brag.location;

import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.auth.security.JwtService;
import com.example.Brag.auth.security.SecurityConfig;
import com.example.Brag.auth.security.SecurityErrorWriter;
import com.example.Brag.location.dto.DriverAvailabilityResponse;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import java.time.Instant;
import java.util.Optional;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;

/**
 * Kiểm tra API cập nhật vị trí qua HTTP thật (MockMvc): chỉ DRIVER, validate tọa độ,
 * và mã 204 khớp Postman thư mục 02.
 */
@WebMvcTest(controllers = LocationController.class)
@Import({SecurityConfig.class, JwtService.class, SecurityErrorWriter.class})
class LocationControllerTest {

    @Autowired
    private MockMvc mvc;

    @Autowired
    private JwtService jwtService;

    @MockitoBean
    private UserRepository userRepository;

    @MockitoBean
    private LocationService locationService;

    @MockitoBean
    private DriverAvailabilityService driverAvailabilityService;

    @Test
    void driver_setsAvailability_returns200() throws Exception {
        givenUser(5L, Role.DRIVER);
        when(driverAvailabilityService.setAvailability(5L, true))
                .thenReturn(new DriverAvailabilityResponse(true,
                        Instant.parse("2026-11-03T02:15:00Z")));

        mvc.perform(patch("/api/v1/drivers/me/availability")
                        .header(HttpHeaders.AUTHORIZATION, bearer(5L, Role.DRIVER))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"online\":true}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.online").value(true))
                .andExpect(jsonPath("$.updatedAt").value("2026-11-03T02:15:00Z"));

        verify(driverAvailabilityService).setAvailability(5L, true);
    }

    @Test
    void passenger_setsAvailability_returns403() throws Exception {
        givenUser(2L, Role.PASSENGER);

        mvc.perform(patch("/api/v1/drivers/me/availability")
                        .header(HttpHeaders.AUTHORIZATION, bearer(2L, Role.PASSENGER))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"online\":true}"))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("FORBIDDEN"));

        verifyNoInteractions(driverAvailabilityService);
    }

    @Test
    void driver_updatesOwnLocation_returns204() throws Exception {
        givenUser(5L, Role.DRIVER);

        mvc.perform(put("/api/v1/drivers/me/location")
                        .header(HttpHeaders.AUTHORIZATION, bearer(5L, Role.DRIVER))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"lat\":21.0055,\"lng\":105.8432}"))
                .andExpect(status().isNoContent());

        verify(locationService).updateLocation(5L, 21.0055, 105.8432);
    }

    @Test
    void passenger_returns403Forbidden() throws Exception {
        givenUser(2L, Role.PASSENGER);

        mvc.perform(put("/api/v1/drivers/me/location")
                        .header(HttpHeaders.AUTHORIZATION, bearer(2L, Role.PASSENGER))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"lat\":21.0055,\"lng\":105.8432}"))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("FORBIDDEN"));

        verifyNoInteractions(locationService);
    }

    @Test
    void withoutToken_returns401Unauthorized() throws Exception {
        mvc.perform(put("/api/v1/drivers/me/location")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"lat\":21.0055,\"lng\":105.8432}"))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("UNAUTHORIZED"));

        verifyNoInteractions(locationService);
    }

    @Test
    void latitudeOutsideRange_returns400WithFieldDetail() throws Exception {
        givenUser(5L, Role.DRIVER);

        mvc.perform(put("/api/v1/drivers/me/location")
                        .header(HttpHeaders.AUTHORIZATION, bearer(5L, Role.DRIVER))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"lat\":91,\"lng\":105.8432}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"))
                .andExpect(jsonPath("$.details[0].field").value("lat"));

        verifyNoInteractions(locationService);
    }

    @Test
    void missingCoordinates_returns400ValidationError() throws Exception {
        givenUser(5L, Role.DRIVER);

        mvc.perform(put("/api/v1/drivers/me/location")
                        .header(HttpHeaders.AUTHORIZATION, bearer(5L, Role.DRIVER))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"))
                .andExpect(jsonPath("$.details.length()").value(2));

        verifyNoInteractions(locationService);
    }

    private void givenUser(Long id, Role role) {
        User user = new User("u" + id + "@brag.local", "hash", "Người dùng " + id, "0900000000", role);
        user.setId(id);
        when(userRepository.findById(id)).thenReturn(Optional.of(user));
    }

    private String bearer(Long userId, Role role) {
        return "Bearer " + jwtService.issue(userId, role);
    }
}
