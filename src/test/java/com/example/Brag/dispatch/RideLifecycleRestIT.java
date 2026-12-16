package com.example.Brag.dispatch;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.ride.Ride;
import com.example.Brag.ride.RideRepository;
import com.example.Brag.support.IntegrationTestBase;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.VehicleType;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/** REST end-to-end ride lifecycle tests backed by the PostgreSQL 16 Testcontainer. */
class RideLifecycleRestIT extends IntegrationTestBase {

    // TV4/TV3 demo pickup is 21.00500, 105.84300; this point is ~111 m north of it.
    private static final double HAPPY_LAT = 21.0060;
    private static final double HAPPY_LNG = 105.8430;
    private static final double CASCADE_LAT = -36.8485;
    private static final double CASCADE_LNG = 174.7633;
    private static final double CANCEL_LAT = -43.5321;
    private static final double CANCEL_LNG = 172.6362;
    private static final double ROLE_LAT = -45.8788;
    private static final double ROLE_LNG = 170.5028;
    private static final Duration OFFER_WAIT = Duration.ofSeconds(5);

    @Autowired private ObjectMapper objectMapper;
    @Autowired private RideRepository rideRepository;
    @Autowired private JdbcTemplate jdbcTemplate;

    private final List<TrackedRide> ridesForCleanup = new ArrayList<>();

    @Test
    void passengerLifecycleOverRest_completesRideAndNotifiesPassenger() throws Exception {
        TestUser passenger = login(createPassenger());
        TestUser nearestDriver = readyDriver(HAPPY_LAT, HAPPY_LNG);
        readyDriver(HAPPY_LAT + 0.002, HAPPY_LNG);

        long rideId = createRide(passenger, HAPPY_LAT, HAPPY_LNG);
        assertDispatching(passenger, rideId);
        JsonNode offer = awaitCurrentOffer(nearestDriver, rideId);
        assertThat(Instant.parse(offer.path("expiresAt").asText())).isAfter(Instant.now());
        assertThat(offer.path("ttlSeconds").asLong()).isPositive();
        assertThat(pendingOfferCount(rideId, nearestDriver.id())).isEqualTo(1);

        mvc.perform(withAuth(ridePath(rideId, "accept"), nearestDriver))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("ACCEPTED"))
                .andExpect(jsonPath("$.driver.id").value(nearestDriver.id()));
        mvc.perform(withAuth(ridePath(rideId, "arrive"), nearestDriver))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("ARRIVED"));
        mvc.perform(withAuth(ridePath(rideId, "start"), nearestDriver))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("IN_PROGRESS"));
        mvc.perform(withAuth(ridePath(rideId, "complete"), nearestDriver))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("COMPLETED"));

        mvc.perform(withAuth(get("/api/v1/rides/{id}", rideId), passenger))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("COMPLETED"))
                .andExpect(jsonPath("$.driver.id").value(nearestDriver.id()))
                .andExpect(jsonPath("$.driver.vehicleType").value("CAR_4"))
                .andExpect(jsonPath("$.fare").isNumber());
        assertThat(driverProfileRepository.findById(nearestDriver.id()).orElseThrow().getCurrentRideId())
                .isNull();
        assertNotificationTypes(passenger, "RIDE_ACCEPTED", "RIDE_DRIVER_ARRIVED", "RIDE_COMPLETED");
    }

    @Test
    void rejectingFirstOffer_dispatchesNextDriverAndSecondDriverCompletesRide() throws Exception {
        TestUser passenger = login(createPassenger());
        TestUser firstDriver = readyDriver(CASCADE_LAT, CASCADE_LNG);
        TestUser secondDriver = readyDriver(CASCADE_LAT + 0.002, CASCADE_LNG);

        long rideId = createRide(passenger, CASCADE_LAT, CASCADE_LNG);
        assertDispatching(passenger, rideId);
        awaitCurrentOffer(firstDriver, rideId);

        mvc.perform(withAuth(ridePath(rideId, "reject"), firstDriver))
                .andExpect(status().isNoContent());

        JsonNode secondOffer = awaitCurrentOffer(secondDriver, rideId);
        assertThat(Instant.parse(secondOffer.path("expiresAt").asText())).isAfter(Instant.now());
        mvc.perform(withAuth(get("/api/v1/drivers/me/offers/current"), firstDriver))
                .andExpect(status().isNoContent());
        assertThat(jdbcTemplate.queryForObject(
                "SELECT result FROM ride_dispatch_attempts WHERE ride_id = ? AND driver_id = ?",
                String.class, rideId, firstDriver.id())).isEqualTo("REJECTED");
        assertThat(pendingOfferCount(rideId, secondDriver.id())).isEqualTo(1);

        mvc.perform(withAuth(ridePath(rideId, "accept"), secondDriver))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("ACCEPTED"));
        completeRide(secondDriver, rideId);

        mvc.perform(withAuth(get("/api/v1/rides/{id}", rideId), passenger))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("COMPLETED"))
                .andExpect(jsonPath("$.driver.id").value(secondDriver.id()));
        assertThat(driverProfileRepository.findById(secondDriver.id()).orElseThrow().getCurrentRideId())
                .isNull();
    }

    @Test
    void passengerCancellationDuringDispatch_makesLateAcceptConflict() throws Exception {
        TestUser passenger = login(createPassenger());
        TestUser firstDriver = readyDriver(CANCEL_LAT, CANCEL_LNG);
        readyDriver(CANCEL_LAT + 0.002, CANCEL_LNG);

        long rideId = createRide(passenger, CANCEL_LAT, CANCEL_LNG);
        assertDispatching(passenger, rideId);
        awaitCurrentOffer(firstDriver, rideId);

        mvc.perform(withAuth(post("/api/v1/rides/{id}/cancel", rideId)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"reason\":\"CHANGED_MIND\"}"), passenger))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("CANCELLED"));

        mvc.perform(withAuth(ridePath(rideId, "accept"), firstDriver))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("OFFER_NOT_ACTIVE"));
        mvc.perform(withAuth(get("/api/v1/drivers/me/offers/current"), firstDriver))
                .andExpect(status().isNoContent());
        assertThat(jdbcTemplate.queryForObject(
                "SELECT result FROM ride_dispatch_attempts WHERE ride_id = ? AND driver_id = ?",
                String.class, rideId, firstDriver.id())).isEqualTo("CANCELLED");
    }

    @Test
    void wrongRoleAndSkippedLifecycleState_areRejectedOverRest() throws Exception {
        TestUser passenger = login(createPassenger());
        TestUser driver = readyDriver(ROLE_LAT, ROLE_LNG);
        readyDriver(ROLE_LAT + 0.002, ROLE_LNG);

        long rideId = createRide(passenger, ROLE_LAT, ROLE_LNG);
        awaitCurrentOffer(driver, rideId);

        mvc.perform(withAuth(ridePath(rideId, "accept"), passenger))
                .andExpect(status().isForbidden());
        mvc.perform(withAuth(ridePath(rideId, "arrive"), passenger))
                .andExpect(status().isForbidden());
        mvc.perform(withAuth(ridePath(rideId, "accept"), driver))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("ACCEPTED"));
        mvc.perform(withAuth(ridePath(rideId, "complete"), driver))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("INVALID_STATE_TRANSITION"));
    }

    @AfterEach
    void cancelAnyRideLeftActiveByAFailedAssertion() throws Exception {
        for (TrackedRide tracked : ridesForCleanup) {
            Ride ride = rideRepository.findById(tracked.rideId()).orElse(null);
            if (ride == null || (ride.getStatus() != RideStatus.SEARCHING
                    && ride.getStatus() != RideStatus.DISPATCHING
                    && ride.getStatus() != RideStatus.ACCEPTED)) {
                continue;
            }
            mvc.perform(withAuth(post("/api/v1/rides/{id}/cancel", tracked.rideId())
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"reason\":\"OTHER\"}"), tracked.passenger()))
                    .andExpect(status().isOk());
        }
    }

    private TestUser login(TestUser fixtureUser) throws Exception {
        String body = """
                {"email":"%s","password":"%s"}
                """.formatted(fixtureUser.email(), PASSWORD);
        MvcResult result = mvc.perform(post("/api/v1/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(body))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.user.id").value(fixtureUser.id()))
                .andExpect(jsonPath("$.user.role").value(fixtureUser.role().name()))
                .andReturn();
        String accessToken = objectMapper.readTree(result.getResponse().getContentAsString())
                .path("accessToken").asText();
        assertThat(accessToken).isNotBlank();
        return new TestUser(fixtureUser.id(), fixtureUser.email(), fixtureUser.role(), "Bearer " + accessToken);
    }

    private TestUser readyDriver(double lat, double lng) throws Exception {
        TestUser driver = login(createDriver(VehicleType.CAR_4));
        mvc.perform(withAuth(patch("/api/v1/drivers/me/availability"), driver)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"online\":true}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.online").value(true));
        mvc.perform(withAuth(put("/api/v1/drivers/me/location"), driver)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"lat\":%s,\"lng\":%s}".formatted(lat, lng)))
                .andExpect(status().isNoContent());
        return driver;
    }

    private long createRide(TestUser passenger, double pickupLat, double pickupLng) throws Exception {
        String body = """
                {"pickup":{"lat":%s,"lng":%s,"address":"Week 7 REST pickup"},
                 "dropoff":{"lat":%s,"lng":%s,"address":"Week 7 REST dropoff"},
                 "vehicleType":"CAR_4"}
                """.formatted(pickupLat, pickupLng, pickupLat + 0.01, pickupLng + 0.01);
        MvcResult result = mvc.perform(withAuth(post("/api/v1/rides"), passenger)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(body))
                .andExpect(status().isCreated())
                // POST response represents the initially committed SEARCHING state; Cascade runs after commit.
                .andExpect(jsonPath("$.status").value("SEARCHING"))
                .andReturn();
        long rideId = objectMapper.readTree(result.getResponse().getContentAsString()).path("id").asLong();
        ridesForCleanup.add(new TrackedRide(passenger, rideId));
        return rideId;
    }

    private void assertDispatching(TestUser passenger, long rideId) throws Exception {
        mvc.perform(withAuth(get("/api/v1/rides/{id}", rideId), passenger))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("DISPATCHING"));
    }

    private JsonNode awaitCurrentOffer(TestUser driver, long expectedRideId) throws Exception {
        long deadline = System.nanoTime() + OFFER_WAIT.toNanos();
        do {
            MvcResult result = mvc.perform(withAuth(get("/api/v1/drivers/me/offers/current"), driver))
                    .andReturn();
            int statusCode = result.getResponse().getStatus();
            if (statusCode == 200) {
                JsonNode offer = objectMapper.readTree(result.getResponse().getContentAsString());
                assertThat(offer.path("rideId").asLong()).isEqualTo(expectedRideId);
                return offer;
            }
            assertThat(statusCode).isEqualTo(204);
            Thread.sleep(25);
        } while (System.nanoTime() < deadline);
        throw new AssertionError("Timed out waiting for a current offer for ride " + expectedRideId);
    }

    private int pendingOfferCount(long rideId, long driverId) {
        Integer count = jdbcTemplate.queryForObject(
                "SELECT count(*) FROM ride_dispatch_attempts"
                        + " WHERE ride_id = ? AND driver_id = ? AND result = 'PENDING'",
                Integer.class, rideId, driverId);
        return count == null ? 0 : count;
    }

    private void completeRide(TestUser driver, long rideId) throws Exception {
        mvc.perform(withAuth(ridePath(rideId, "arrive"), driver))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("ARRIVED"));
        mvc.perform(withAuth(ridePath(rideId, "start"), driver))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("IN_PROGRESS"));
        mvc.perform(withAuth(ridePath(rideId, "complete"), driver))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("COMPLETED"));
    }

    private void assertNotificationTypes(TestUser passenger, String... expectedTypes) throws Exception {
        MvcResult result = mvc.perform(withAuth(get("/api/v1/notifications"), passenger))
                .andExpect(status().isOk())
                .andReturn();
        JsonNode notifications = objectMapper.readTree(result.getResponse().getContentAsString()).path("content");
        List<String> actualTypes = new ArrayList<>();
        notifications.forEach(notification -> actualTypes.add(notification.path("type").asText()));
        assertThat(actualTypes).contains(expectedTypes);
    }

    private static MockHttpServletRequestBuilder ridePath(long rideId, String action) {
        return post("/api/v1/rides/{id}/{action}", rideId, action);
    }

    private record TrackedRide(TestUser passenger, long rideId) {
    }
}
