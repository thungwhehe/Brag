package com.example.Brag.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.auth.security.JwtService;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.DriverProfileRepository;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import java.util.concurrent.ThreadLocalRandom;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;

/**
 * Test âm cho API quản lý tài xế, chạy với PostgreSQL thật (FR-13, FR-14).
 * Cần DB: {@code docker compose up -d db} rồi {@code ./gradlew integrationTest}.
 * Mỗi lần chạy dùng email, biển số ngẫu nhiên nên chạy lại nhiều lần không đụng nhau.
 */
@Tag("integration")
@SpringBootTest
@AutoConfigureMockMvc
class AdminDriverIT {

    @Autowired
    private MockMvc mvc;

    @Autowired
    private JwtService jwtService;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private DriverProfileRepository driverProfileRepository;

    private String adminToken;
    private String run;

    @BeforeEach
    void setUp() {
        run = String.valueOf(ThreadLocalRandom.current().nextInt(100_000, 999_999));
        User admin = userRepository.save(new User("admin-it-" + run + "@brag.local", "x", "Admin IT",
                "0900000000", Role.ADMIN));
        adminToken = "Bearer " + jwtService.issue(admin.getId(), Role.ADMIN);
    }

    @Test
    void createDriver_samePlateWithSpacesAndLowercase_returns409() throws Exception {
        String plate = "IT-" + run;                      // ví dụ IT-123456
        String sameWithSpaces = " it -" + run.substring(0, 3) + " " + run.substring(3);

        mvc.perform(createDriver("d1-" + run + "@brag.local", plate))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.vehiclePlate").value(plate))
                .andExpect(jsonPath("$.approved").value(false))
                .andExpect(jsonPath("$.online").value(false));

        mvc.perform(createDriver("d2-" + run + "@brag.local", sameWithSpaces))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("PLATE_ALREADY_EXISTS"));
    }

    @Test
    void createDriver_duplicateEmailDifferentCase_returns409() throws Exception {
        mvc.perform(createDriver("d3-" + run + "@brag.local", "IA-" + run)).andExpect(status().isCreated());

        mvc.perform(createDriver("D3-" + run + "@BRAG.local", "IB-" + run))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("EMAIL_ALREADY_EXISTS"));
    }

    @Test
    void approveThenRevoke_driverGoesOffline() throws Exception {
        mvc.perform(createDriver("d4-" + run + "@brag.local", "IC-" + run)).andExpect(status().isCreated());
        Long driverId = userRepository.findByEmailIgnoreCase("d4-" + run + "@brag.local").orElseThrow().getId();

        mvc.perform(approval(driverId, true))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.approved").value(true));

        // Tài xế đã duyệt bật online (API của TV3 sau này; ở đây sửa thẳng DB)
        DriverProfile profile = driverProfileRepository.findById(driverId).orElseThrow();
        profile.setOnline(true);
        driverProfileRepository.saveAndFlush(profile);

        mvc.perform(approval(driverId, false))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.approved").value(false))
                .andExpect(jsonPath("$.online").value(false));
        assertThat(driverProfileRepository.findById(driverId).orElseThrow().isOnline()).isFalse();
    }

    @Test
    void listPendingDrivers_filtersByApprovedAndQuery() throws Exception {
        mvc.perform(createDriver("d5-" + run + "@brag.local", "ID-" + run)).andExpect(status().isCreated());

        mvc.perform(get("/api/v1/admin/drivers").header(HttpHeaders.AUTHORIZATION, adminToken)
                        .param("approved", "false").param("q", "id-" + run))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.totalElements").value(1))
                .andExpect(jsonPath("$.content[0].email").value("d5-" + run + "@brag.local"))
                .andExpect(jsonPath("$.page").value(0))
                .andExpect(jsonPath("$.size").value(20));
    }

    @Test
    void approveUnknownDriver_returns404() throws Exception {
        mvc.perform(approval(999_999_999L, true))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.code").value("NOT_FOUND"));
    }

    private org.springframework.test.web.servlet.RequestBuilder createDriver(String email, String plate) {
        return post("/api/v1/admin/drivers").header(HttpHeaders.AUTHORIZATION, adminToken)
                .contentType(MediaType.APPLICATION_JSON)
                .content("""
                        {"email":"%s","password":"Brag@123","fullName":"Tài Xế IT","phone":"0911222333",
                         "vehiclePlate":"%s","vehicleType":"CAR_4"}
                        """.formatted(email, plate));
    }

    private org.springframework.test.web.servlet.RequestBuilder approval(Long driverId, boolean approved) {
        return patch("/api/v1/admin/drivers/{id}/approval", driverId)
                .header(HttpHeaders.AUTHORIZATION, adminToken)
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"approved\":" + approved + "}");
    }
}
