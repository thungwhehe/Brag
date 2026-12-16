package com.example.Brag.dispatch;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;

import com.example.Brag.common.error.ErrorCodes;
import com.example.Brag.ride.Ride;
import com.example.Brag.ride.RideRepository;
import com.example.Brag.support.IntegrationTestBase;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.User;
import com.example.Brag.user.VehicleType;
import java.math.BigDecimal;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

/** PostgreSQL lock tests use the proxied service and REST endpoint on independent worker threads. */
class RideAcceptConcurrencyIT extends IntegrationTestBase {

    @Autowired private RideRepository rideRepository;
    @Autowired private RideDispatchAttemptRepository attemptRepository;
    @Autowired private DispatchService dispatchService;

    @Test
    void tenDriversRacingForOneRide_canOnlyAcceptTheSingleActiveOffer() throws Exception {
        TestUser passenger = createPassenger();
        List<TestUser> drivers = new ArrayList<>();
        for (int i = 0; i < 10; i++) {
            drivers.add(createDriver(VehicleType.CAR_4));
        }
        Ride ride = dispatchingRide(passenger);
        TestUser invitedDriver = drivers.get(0);
        addOffer(ride, invitedDriver);

        List<String> results = race(drivers, ride.getId());

        assertThat(results).containsExactlyInAnyOrder(
                "ACCEPTED",
                "OFFER_NOT_ACTIVE", "OFFER_NOT_ACTIVE", "OFFER_NOT_ACTIVE", "OFFER_NOT_ACTIVE",
                "OFFER_NOT_ACTIVE", "OFFER_NOT_ACTIVE", "OFFER_NOT_ACTIVE", "OFFER_NOT_ACTIVE",
                "OFFER_NOT_ACTIVE");
        assertThat(rideRepository.findById(ride.getId()).orElseThrow().getDriver().getId())
                .isEqualTo(invitedDriver.id());
        assertThat(driverProfileRepository.findById(invitedDriver.id()).orElseThrow().getCurrentRideId())
                .isEqualTo(ride.getId());
        assertThat(attemptRepository.findAll().stream()
                .filter(attempt -> ride.getId().equals(attempt.getRideId())))
                .singleElement()
                .satisfies(attempt -> assertThat(attempt.getResult()).isEqualTo(DispatchAttemptResult.ACCEPTED));
    }

    @Test
    void tenDuplicateRequestsFromInvitedDriver_canOnlyCommitOnce() throws Exception {
        TestUser passenger = createPassenger();
        TestUser driver = createDriver(VehicleType.CAR_4);
        Ride ride = dispatchingRide(passenger);
        addOffer(ride, driver);

        List<String> results = race(java.util.Collections.nCopies(10, driver), ride.getId());

        assertThat(results.stream().filter("ACCEPTED"::equals).count()).isEqualTo(1);
        assertThat(results.stream().filter(ErrorCodes.OFFER_NOT_ACTIVE::equals).count()).isEqualTo(9);
        assertThat(rideRepository.findById(ride.getId()).orElseThrow().getStatus())
                .isEqualTo(RideStatus.ACCEPTED);
    }

    @Test
    void tenConcurrentRestAcceptRequests_returnOne200AndNine409() throws Exception {
        TestUser passenger = createPassenger();
        List<TestUser> drivers = new ArrayList<>();
        for (int i = 0; i < 10; i++) {
            drivers.add(createDriver(VehicleType.CAR_4));
        }
        Ride ride = dispatchingRide(passenger);
        TestUser invitedDriver = drivers.get(0);
        addOffer(ride, invitedDriver);

        List<Integer> statuses = raceRest(drivers, ride.getId());

        assertThat(statuses).containsExactlyInAnyOrder(
                200, 409, 409, 409, 409, 409, 409, 409, 409, 409);
        Ride acceptedRide = rideRepository.findById(ride.getId()).orElseThrow();
        assertThat(acceptedRide.getStatus()).isEqualTo(RideStatus.ACCEPTED);
        assertThat(acceptedRide.getDriver().getId()).isEqualTo(invitedDriver.id());
        assertThat(driverProfileRepository.findById(invitedDriver.id()).orElseThrow().getCurrentRideId())
                .isEqualTo(ride.getId());
        assertThat(attemptRepository.findAll().stream()
                .filter(attempt -> ride.getId().equals(attempt.getRideId())))
                .singleElement()
                .satisfies(attempt -> assertThat(attempt.getResult()).isEqualTo(DispatchAttemptResult.ACCEPTED));
    }

    private List<String> race(List<TestUser> drivers, Long rideId) throws Exception {
        ExecutorService executor = Executors.newFixedThreadPool(10);
        CountDownLatch ready = new CountDownLatch(10);
        CountDownLatch start = new CountDownLatch(1);
        try {
            List<Future<String>> futures = new ArrayList<>();
            for (TestUser driver : drivers) {
                futures.add(executor.submit(() -> {
                    ready.countDown();
                    if (!start.await(10, TimeUnit.SECONDS)) {
                        throw new IllegalStateException("Concurrent start timed out");
                    }
                    try {
                        dispatchService.acceptRide(driver.id(), rideId);
                        return "ACCEPTED";
                    } catch (com.example.Brag.common.error.ApiException exception) {
                        return exception.getCode();
                    }
                }));
            }
            assertThat(ready.await(10, TimeUnit.SECONDS)).isTrue();
            start.countDown();
            List<String> results = new ArrayList<>();
            for (Future<String> future : futures) {
                results.add(future.get(30, TimeUnit.SECONDS));
            }
            return results;
        } finally {
            executor.shutdownNow();
        }
    }

    private List<Integer> raceRest(List<TestUser> drivers, Long rideId) throws Exception {
        ExecutorService executor = Executors.newFixedThreadPool(10);
        CountDownLatch ready = new CountDownLatch(10);
        CountDownLatch start = new CountDownLatch(1);
        try {
            List<Future<Integer>> futures = new ArrayList<>();
            for (TestUser driver : drivers) {
                futures.add(executor.submit(() -> {
                    ready.countDown();
                    if (!start.await(10, TimeUnit.SECONDS)) {
                        throw new IllegalStateException("Concurrent start timed out");
                    }
                    MockHttpServletRequestBuilder request = post("/api/v1/rides/{rideId}/accept", rideId)
                            .header(HttpHeaders.AUTHORIZATION, driver.bearer());
                    MvcResult result = mvc.perform(request).andReturn();
                    return result.getResponse().getStatus();
                }));
            }
            assertThat(ready.await(10, TimeUnit.SECONDS)).isTrue();
            start.countDown();
            List<Integer> statuses = new ArrayList<>();
            for (Future<Integer> future : futures) {
                statuses.add(future.get(30, TimeUnit.SECONDS));
            }
            return statuses;
        } finally {
            executor.shutdownNow();
        }
    }

    private Ride dispatchingRide(TestUser passenger) {
        User passengerUser = userRepository.findById(passenger.id()).orElseThrow();
        Ride ride = new Ride(passengerUser, 21.005, 105.843, "Pickup",
                21.0288, 105.8522, "Dropoff", new BigDecimal("2.81"),
                new BigDecimal("1.0"), 38_000L);
        ride.setStatus(RideStatus.DISPATCHING);
        return rideRepository.saveAndFlush(ride);
    }

    private void addOffer(Ride ride, TestUser driver) {
        Instant offeredAt = Instant.now();
        attemptRepository.saveAndFlush(new RideDispatchAttempt(ride.getId(), driver.id(), 3,
                0.1, 0.1, offeredAt, offeredAt.plusSeconds(60)));
    }
}
