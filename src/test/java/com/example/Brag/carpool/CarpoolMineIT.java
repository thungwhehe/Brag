package com.example.Brag.carpool;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.options;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

import com.example.Brag.support.IntegrationTestBase;
import java.time.Instant;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;

class CarpoolMineIT extends IntegrationTestBase {
    @Autowired CarpoolTripRepository trips;
    @Autowired CarpoolBookingService bookings;

    @Test
    void myTripsAndBookingsAreScopedAndMatchContract() throws Exception {
        TestUser driver = createDriver(), otherDriver = createDriver();
        TestUser passenger = createPassenger(), otherPassenger = createPassenger();
        CarpoolTrip first = trip(driver.id(), 3600), later = trip(driver.id(), 7200);
        trip(otherDriver.id(), 10800);
        bookings.book(first.getId(), passenger.id(), CarpoolBookingServiceTest.request(1));
        bookings.book(first.getId(), otherPassenger.id(), CarpoolBookingServiceTest.request(1));
        mvc.perform(withAuth(get("/api/v1/carpool/trips/mine").param("size", "1"), driver))
                .andExpect(status().isOk()).andExpect(jsonPath("$.totalElements").value(2))
                .andExpect(jsonPath("$.content[0].id").value(later.getId()))
                .andExpect(jsonPath("$.totalPages").value(2));
        mvc.perform(withAuth(get("/api/v1/carpool/trips/mine").param("page", "1").param("size", "1"), driver))
                .andExpect(status().isOk()).andExpect(jsonPath("$.content[0].id").value(first.getId()));
        mvc.perform(withAuth(get("/api/v1/carpool/bookings/mine"), passenger))
                .andExpect(status().isOk()).andExpect(jsonPath("$.totalElements").value(1))
                .andExpect(jsonPath("$.content[0].passenger.id").value(passenger.id()))
                .andExpect(jsonPath("$.content[0].trip.origin.text").value("Bách khoa"))
                .andExpect(jsonPath("$.content[0].trip.driver.id").value(driver.id()))
                .andExpect(jsonPath("$.content[0].trip.departureTime").isNotEmpty());
    }

    @Test
    void mineEndpointsEnforceRoleAndSession() throws Exception {
        TestUser passenger = createPassenger(), driver = createDriver(), admin = createAdmin();
        for (String path : new String[]{"/api/v1/carpool/trips/mine", "/api/v1/carpool/bookings/mine"}) {
            mvc.perform(get(path)).andExpect(status().isUnauthorized());
            mvc.perform(withAuth(get(path), admin)).andExpect(status().isForbidden());
            mvc.perform(withAuth(get(path).param("page", "invalid"), admin)).andExpect(status().isForbidden());
        }
        mvc.perform(withAuth(get("/api/v1/carpool/trips/mine"), passenger)).andExpect(status().isForbidden());
        mvc.perform(withAuth(get("/api/v1/carpool/bookings/mine"), driver)).andExpect(status().isForbidden());
        mvc.perform(withAuth(get("/api/v1/carpool/bookings/mine"), passenger))
                .andExpect(status().isOk()).andExpect(jsonPath("$.content.length()").value(0));
    }

    @Test
    void browserPreflightAllowsOnlyConfiguredOrigin() throws Exception {
        mvc.perform(options("/api/v1/carpool/trips").header(HttpHeaders.ORIGIN, "http://localhost:5173")
                .header(HttpHeaders.ACCESS_CONTROL_REQUEST_METHOD, "POST")
                .header(HttpHeaders.ACCESS_CONTROL_REQUEST_HEADERS, "authorization,content-type"))
                .andExpect(status().isOk()).andExpect(header().string(HttpHeaders.ACCESS_CONTROL_ALLOW_ORIGIN, "http://localhost:5173"));
        mvc.perform(options("/api/v1/carpool/trips").header(HttpHeaders.ORIGIN, "https://unlisted.example")
                .header(HttpHeaders.ACCESS_CONTROL_REQUEST_METHOD, "POST"))
                .andExpect(status().isForbidden());
        mvc.perform(get("/api/v1/carpool/trips").header(HttpHeaders.ORIGIN, "http://localhost:5173"))
                .andExpect(status().isUnauthorized());
    }

    private CarpoolTrip trip(long driverId, long seconds) {
        return trips.saveAndFlush(new CarpoolTrip(driverId, "Bách khoa", 21, 105, "Nội Bài", 22, 106,
                Instant.now().plusSeconds(seconds), (short) 3, 120_000));
    }
}
