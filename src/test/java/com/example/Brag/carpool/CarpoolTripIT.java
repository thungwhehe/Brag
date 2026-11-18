package com.example.Brag.carpool;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.support.IntegrationTestBase;
import java.time.Duration;
import java.time.Instant;
import org.hamcrest.Matchers;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

/**
 * POST /api/v1/carpool/trips với PostgreSQL thật (FR-18): JWT thật, entity khớp schema V1.
 * Chạy bằng {@code ./gradlew integrationTest} (cần Docker, xem {@link IntegrationTestBase}).
 */
class CarpoolTripIT extends IntegrationTestBase {

    private TestUser driver;
    private TestUser passenger;
    private String plate;

    @Autowired
    private CarpoolTripRepository trips;

    @BeforeEach
    void setUp() {
        driver = createDriver();
        plate = driverProfileRepository.findById(driver.id()).orElseThrow().getVehiclePlate();
        passenger = createPassenger();
    }

    @Test
    void driver_createsTrip_returns201WithDriverFromToken() throws Exception {
        mvc.perform(createTrip(driver, inMinutes(60 * 24)))
                .andExpect(status().isCreated())
                .andExpect(header().string(HttpHeaders.LOCATION, Matchers.startsWith("/api/v1/carpool/trips/")))
                .andExpect(jsonPath("$.id").isNumber())
                .andExpect(jsonPath("$.driver.id").value(driver.id()))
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
        mvc.perform(createTrip(driver, inMinutes(10)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"))
                .andExpect(jsonPath("$.message").value("Dữ liệu không hợp lệ"))
                .andExpect(jsonPath("$.details[0].field").value("departureTime"))
                .andExpect(jsonPath("$.details[0].message").value("Giờ khởi hành phải sau hiện tại ít nhất 30 phút"));
    }

    @Test
    void unapprovedDriver_returns409() throws Exception {
        mvc.perform(createTrip(createUnapprovedDriver(), inMinutes(60 * 24)))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("DRIVER_NOT_APPROVED"));
    }

    @Test
    void passenger_returns403() throws Exception {
        mvc.perform(createTrip(passenger, inMinutes(60 * 24)))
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
    void listsTripsWithOptionalFilters() throws Exception {
        String run = uniqueSuffix();
        CarpoolTrip trip = trips.save(new CarpoolTrip(driver.id(), "Bách Khoa " + run, 21, 105,
                "Nội Bài " + run, 22, 106, inMinutes(1440), (short) 3, 120_000));
        mvc.perform(withAuth(get("/api/v1/carpool/trips"), passenger))
                .andExpect(status().isOk());
        mvc.perform(withAuth(get("/api/v1/carpool/trips").param("to", "nội bài " + run), passenger))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content[0].id").value(trip.getId()));
        mvc.perform(withAuth(get("/api/v1/carpool/trips")
                        .param("from", "bách khoa " + run).param("to", "NỘI BÀI " + run), passenger))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content[0].id").value(trip.getId()));
    }

    @Test
    void passengerListsAndBooksTrip_andDuplicateIsRejected() throws Exception {
        String run = uniqueSuffix();
        CarpoolTrip trip = trips.save(new CarpoolTrip(driver.id(), "Bách khoa " + run, 21, 105,
                "Nội Bài", 22, 106, inMinutes(1440), (short) 3, 120_000));
        mvc.perform(get("/api/v1/carpool/trips").param("from", run)
                        .header(HttpHeaders.AUTHORIZATION, passenger.bearer()))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content[0].id").value(trip.getId()));
        mvc.perform(get("/api/v1/carpool/trips/{id}", trip.getId())
                        .header(HttpHeaders.AUTHORIZATION, passenger.bearer()))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.driver.id").value(driver.id()));
        String body = """
                {"seats":1,"pickup":{"text":"Cổng trường","lat":21.0,"lng":105.0}}
                """;
        mvc.perform(post("/api/v1/carpool/trips/{id}/bookings", trip.getId())
                        .header(HttpHeaders.AUTHORIZATION, passenger.bearer())
                        .contentType(MediaType.APPLICATION_JSON).content(body))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.tripId").value(trip.getId()))
                .andExpect(jsonPath("$.totalPrice").value(120000));
        mvc.perform(post("/api/v1/carpool/trips/{id}/bookings", trip.getId())
                        .header(HttpHeaders.AUTHORIZATION, passenger.bearer())
                        .contentType(MediaType.APPLICATION_JSON).content(body))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("ALREADY_BOOKED"));
        mvc.perform(post("/api/v1/carpool/trips/{id}/bookings", trip.getId())
                        .header(HttpHeaders.AUTHORIZATION, driver.bearer())
                        .contentType(MediaType.APPLICATION_JSON).content(body))
                .andExpect(status().isForbidden());
    }

    private static Instant inMinutes(long minutes) {
        return Instant.now().plus(Duration.ofMinutes(minutes));
    }

    private static MockHttpServletRequestBuilder createTrip(TestUser user, Instant departure) {
        return withAuth(post("/api/v1/carpool/trips")
                .contentType(MediaType.APPLICATION_JSON)
                .content("""
                        {
                          "origin": {"text": "Đại học Bách khoa Hà Nội", "lat": 21.005, "lng": 105.843},
                          "destination": {"text": "Sân bay Nội Bài", "lat": 21.2212, "lng": 105.8072},
                          "departureTime": "%s",
                          "totalSeats": 3,
                          "pricePerSeat": 120000
                        }
                        """.formatted(departure)), user);
    }
}
