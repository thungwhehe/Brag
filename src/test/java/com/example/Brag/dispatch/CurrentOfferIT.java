package com.example.Brag.dispatch;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.ride.Ride;
import com.example.Brag.ride.RideRepository;
import com.example.Brag.support.IntegrationTestBase;
import com.example.Brag.user.User;
import com.example.Brag.user.VehicleType;
import java.math.BigDecimal;
import java.time.Instant;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/** FR-10: reconnect only returns the requesting driver's unexpired pending offer. */
class CurrentOfferIT extends IntegrationTestBase {

    @Autowired private RideRepository rideRepository;
    @Autowired private RideDispatchAttemptRepository attemptRepository;
    @Autowired private DispatchPersistenceService dispatchPersistenceService;

    @Test
    void currentOfferIsPrivateAndExpiredOffersAreHidden() throws Exception {
        TestUser passenger = createPassenger();
        TestUser invited = createDriver(VehicleType.CAR_4);
        TestUser other = createDriver(VehicleType.CAR_4);
        Ride ride = dispatchingRide(passenger);
        Instant offeredAt = Instant.now();
        RideDispatchAttempt attempt = attemptRepository.saveAndFlush(new RideDispatchAttempt(
                ride.getId(), invited.id(), 3, 0.06, 0.26, offeredAt, offeredAt.plusSeconds(15)));

        mvc.perform(withAuth(get("/api/v1/drivers/me/offers/current"), invited))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.offerId").value(attempt.getId()))
                .andExpect(jsonPath("$.rideId").value(ride.getId()))
                .andExpect(jsonPath("$.pickupDistanceKm").value(0.06))
                .andExpect(jsonPath("$.tripDistanceKm").value(2.81))
                .andExpect(jsonPath("$.passenger.fullName").value("Test PASSENGER"))
                .andExpect(jsonPath("$.ttlSeconds").value(org.hamcrest.Matchers.greaterThan(0)));

        mvc.perform(withAuth(get("/api/v1/drivers/me/offers/current"), other))
                .andExpect(status().isNoContent());

        attempt.setResult(DispatchAttemptResult.TIMEOUT);
        attempt.setRespondedAt(Instant.now());
        attemptRepository.saveAndFlush(attempt);

        Ride expiredRide = dispatchingRide(createPassenger());
        Instant expiredOfferedAt = Instant.now().minusSeconds(30);
        RideDispatchAttempt expiredAttempt = attemptRepository.saveAndFlush(new RideDispatchAttempt(
                expiredRide.getId(), invited.id(), 3, 0.06, 0.26,
                expiredOfferedAt, expiredOfferedAt.plusSeconds(15)));
        assertThat(dispatchPersistenceService.expireOffer(expiredRide.getId(), invited.id(), expiredAttempt.getId()))
                .isTrue();
        mvc.perform(withAuth(get("/api/v1/drivers/me/offers/current"), invited))
                .andExpect(status().isNoContent());
    }

    @Test
    void pendingOfferForCancelledRideIsHiddenBeforeCleanupFinishes() throws Exception {
        TestUser passenger = createPassenger();
        TestUser invited = createDriver(VehicleType.CAR_4);
        Ride ride = dispatchingRide(passenger);
        Instant offeredAt = Instant.now();
        RideDispatchAttempt attempt = attemptRepository.saveAndFlush(new RideDispatchAttempt(
                ride.getId(), invited.id(), 3, 0.06, 0.26, offeredAt, offeredAt.plusSeconds(15)));

        ride.setStatus(RideStatus.CANCELLED);
        rideRepository.saveAndFlush(ride);

        mvc.perform(withAuth(get("/api/v1/drivers/me/offers/current"), invited))
                .andExpect(status().isNoContent());
        assertThat(attemptRepository.findById(attempt.getId()).orElseThrow().getResult())
                .isEqualTo(DispatchAttemptResult.PENDING);
    }

    private Ride dispatchingRide(TestUser passenger) {
        User passengerUser = userRepository.findById(passenger.id()).orElseThrow();
        Ride ride = new Ride(passengerUser, 21.005, 105.843, "Pickup",
                21.0288, 105.8522, "Dropoff", new BigDecimal("2.81"),
                new BigDecimal("1.0"), 38_000L);
        ride.setStatus(RideStatus.DISPATCHING);
        return rideRepository.saveAndFlush(ride);
    }
}
