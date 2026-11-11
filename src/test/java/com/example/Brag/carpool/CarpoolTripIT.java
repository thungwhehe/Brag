package com.example.Brag.carpool;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.auth.security.JwtService;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.DriverProfileRepository;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import com.example.Brag.user.VehicleType;
import java.time.Duration;
import java.time.Instant;
import java.util.concurrent.ThreadLocalRandom;
import org.hamcrest.Matchers;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

/**
 * POST /api/v1/carpool/trips với PostgreSQL thật (FR-18): JWT thật, entity khớp schema V1.
 * Cần DB: {@code docker compose up -d db} rồi {@code ./gradlew integrationTest}.
 */
@Tag("integration")
@SpringBootTest
@AutoConfigureMockMvc
class CarpoolTripIT {

    @Autowired
    private MockMvc mvc;

    @Autowired
    private JwtService jwtService;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private DriverProfileRepository driverProfileRepository;

    private String run;
    private String driverToken;
    private String passengerToken;
    private Long driverId;
    private String plate;

    @Autowired
    private CarpoolTripRepository trips;

    @BeforeEach
    void setUp() {
        run = String.valueOf(ThreadLocalRandom.current().nextInt(100_000, 999_999));
        plate = "CP-" + run;
        driverId = saveDriver("cp-driver-" + run + "@brag.local", plate, true);
        driverToken = "Bearer " + jwtService.issue(driverId, Role.DRIVER);

        User passenger = userRepository.save(new User("cp-passenger-" + run + "@brag.local", "x", "Khách Ghép",
                "0900000000", Role.PASSENGER));
        passengerToken = "Bearer " + jwtService.issue(passenger.getId(), Role.PASSENGER);
    }

    @Test
    void driver_createsTrip_returns201WithDriverFromToken() throws Exception {
        mvc.perform(createTrip(driverToken, inMinutes(60 * 24)))
                .andExpect(status().isCreated())
                .andExpect(header().string(HttpHeaders.LOCATION, Matchers.startsWith("/api/v1/carpool/trips/")))
                .andExpect(jsonPath("$.id").isNumber())
                .andExpect(jsonPath("$.driver.id").value(driverId))
                .andExpect(jsonPath("$.driver.vehiclePlate").value(plate))
                .andExpect(jsonPath("$.driver.vehicleType").value("CAR_4"))
                .andExpect(jsonPath("$.origin.text").value("Đại học Bách khoa Hà Nội"))
                .andExpect(jsonPath("$.totalSeats").value(3))
                .andExpect(jsonPath("$.availableSeats").value(3))
                .andExpect(jsonPath("$.pricePerSeat").value(120000))
                .andExpect(jsonPath("$.currency").value("VND"))
                .andExpect(jsonPath("$.status").value("OPEN"))
                .andExpect(jsonPath("$.createdAt").isNotEmpty());
    }

    @Test
    void departureIn10Minutes_returns400WithFieldDetail() throws Exception {
        mvc.perform(createTrip(driverToken, inMinutes(10)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"))
                .andExpect(jsonPath("$.message").value("Dữ liệu không hợp lệ"))
                .andExpect(jsonPath("$.details[0].field").value("departureTime"))
                .andExpect(jsonPath("$.details[0].message").value("Giờ khởi hành phải sau hiện tại ít nhất 30 phút"));
    }

    @Test
    void unapprovedDriver_returns409() throws Exception {
        Long unapprovedId = saveDriver("cp-new-" + run + "@brag.local", "CPN-" + run, false);

        mvc.perform(createTrip("Bearer " + jwtService.issue(unapprovedId, Role.DRIVER), inMinutes(60 * 24)))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("DRIVER_NOT_APPROVED"));
    }

    @Test
    void passenger_returns403() throws Exception {
        mvc.perform(createTrip(passengerToken, inMinutes(60 * 24)))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("FORBIDDEN"));
    }

    @Test
    void noToken_returns401() throws Exception {
        mvc.perform(createTrip(null, inMinutes(60 * 24)))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("UNAUTHORIZED"));
    }

    @Test
    void passengerListsAndBooksTrip_andDuplicateIsRejected() throws Exception {
        CarpoolTrip trip = trips.save(new CarpoolTrip(driverId, "Bách khoa " + run, 21, 105,
                "Nội Bài", 22, 106, inMinutes(1440), (short) 3, 120_000));
        mvc.perform(get("/api/v1/carpool/trips").param("from", run)
                        .header(HttpHeaders.AUTHORIZATION, passengerToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content[0].id").value(trip.getId()));
        mvc.perform(get("/api/v1/carpool/trips/{id}", trip.getId())
                        .header(HttpHeaders.AUTHORIZATION, passengerToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.driver.id").value(driverId));
        String body = """
                {"seats":1,"pickup":{"text":"Cổng trường","lat":21.0,"lng":105.0}}
                """;
        mvc.perform(post("/api/v1/carpool/trips/{id}/bookings", trip.getId())
                        .header(HttpHeaders.AUTHORIZATION, passengerToken)
                        .contentType(MediaType.APPLICATION_JSON).content(body))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.tripId").value(trip.getId()))
                .andExpect(jsonPath("$.totalPrice").value(120000));
        mvc.perform(post("/api/v1/carpool/trips/{id}/bookings", trip.getId())
                        .header(HttpHeaders.AUTHORIZATION, passengerToken)
                        .contentType(MediaType.APPLICATION_JSON).content(body))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("ALREADY_BOOKED"));
        mvc.perform(post("/api/v1/carpool/trips/{id}/bookings", trip.getId())
                        .header(HttpHeaders.AUTHORIZATION, driverToken)
                        .contentType(MediaType.APPLICATION_JSON).content(body))
                .andExpect(status().isForbidden());
    }

    private Long saveDriver(String email, String vehiclePlate, boolean approved) {
        User driver = userRepository.save(new User(email, "x", "Tài Xế Ghép", "0910000000", Role.DRIVER));
        DriverProfile profile = new DriverProfile(driver, vehiclePlate, VehicleType.CAR_4);
        profile.setApproved(approved);
        driverProfileRepository.save(profile);
        return driver.getId();
    }

    private static Instant inMinutes(long minutes) {
        return Instant.now().plus(Duration.ofMinutes(minutes));
    }

    private static MockHttpServletRequestBuilder createTrip(String token, Instant departure) {
        MockHttpServletRequestBuilder request = post("/api/v1/carpool/trips")
                .contentType(MediaType.APPLICATION_JSON)
                .content("""
                        {
                          "origin": {"text": "Đại học Bách khoa Hà Nội", "lat": 21.005, "lng": 105.843},
                          "destination": {"text": "Sân bay Nội Bài", "lat": 21.2212, "lng": 105.8072},
                          "departureTime": "%s",
                          "totalSeats": 3,
                          "pricePerSeat": 120000
                        }
                        """.formatted(departure));
        return token == null ? request : request.header(HttpHeaders.AUTHORIZATION, token);
    }
}
