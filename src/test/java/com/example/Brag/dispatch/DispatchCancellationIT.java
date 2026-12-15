package com.example.Brag.dispatch;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.ride.Ride;
import com.example.Brag.ride.RideRepository;
import com.example.Brag.support.IntegrationTestBase;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.User;
import com.example.Brag.user.VehicleType;
import java.math.BigDecimal;
import java.time.Instant;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;

/** Passenger cancellation closes an active Dispatch offer before another driver can accept it. */
class DispatchCancellationIT extends IntegrationTestBase {

    @Autowired private RideRepository rideRepository;
    @Autowired private RideDispatchAttemptRepository attemptRepository;
    @Autowired private CascadeDispatchService cascadeDispatchService;

    @Test
    void passengerCancellationDuringCountdownClosesOfferAndRejectsAcceptance() throws Exception {
        ActiveOffer active = createActiveOffer();

        mvc.perform(withAuth(post("/api/v1/rides/" + active.ride().getId() + "/cancel"), active.passenger())
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"reason\":\"CHANGED_MIND\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("CANCELLED"));

        assertThat(attemptRepository.findById(active.offer().getId()).orElseThrow().getResult())
                .isEqualTo(DispatchAttemptResult.CANCELLED);
        mvc.perform(withAuth(get("/api/v1/drivers/me/offers/current"), active.driver()))
                .andExpect(status().isNoContent());
        mvc.perform(withAuth(post("/api/v1/rides/" + active.ride().getId() + "/accept"), active.driver()))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("OFFER_NOT_ACTIVE"));
    }

    @Test
    void concurrentPassengerCancelAndDriverAcceptNeverLeaveAnActiveRide() throws Exception {
        ActiveOffer active = createActiveOffer();
        CountDownLatch ready = new CountDownLatch(2);
        CountDownLatch start = new CountDownLatch(1);
        ExecutorService workers = Executors.newFixedThreadPool(2);
        try {
            Future<Integer> cancel = workers.submit(() -> {
                ready.countDown();
                if (!start.await(10, TimeUnit.SECONDS)) throw new IllegalStateException("Start timed out");
                return mvc.perform(withAuth(post("/api/v1/rides/" + active.ride().getId() + "/cancel"),
                                active.passenger())
                                .contentType(MediaType.APPLICATION_JSON)
                                .content("{\"reason\":\"CHANGED_MIND\"}"))
                        .andReturn().getResponse().getStatus();
            });
            Future<Integer> accept = workers.submit(() -> {
                ready.countDown();
                if (!start.await(10, TimeUnit.SECONDS)) throw new IllegalStateException("Start timed out");
                return mvc.perform(withAuth(post("/api/v1/rides/" + active.ride().getId() + "/accept"),
                                active.driver()))
                        .andReturn().getResponse().getStatus();
            });

            assertThat(ready.await(10, TimeUnit.SECONDS)).isTrue();
            start.countDown();
            assertThat(cancel.get(30, TimeUnit.SECONDS)).isEqualTo(200);
            assertThat(accept.get(30, TimeUnit.SECONDS)).isIn(200, 409);
        } finally {
            workers.shutdownNow();
        }

        Ride persistedRide = rideRepository.findById(active.ride().getId()).orElseThrow();
        assertThat(persistedRide.getStatus()).isEqualTo(RideStatus.CANCELLED);
        assertThat(driverProfileRepository.findById(active.driver().id()).orElseThrow().getCurrentRideId())
                .isNull();
        assertThat(attemptRepository.findById(active.offer().getId()).orElseThrow().getResult())
                .isIn(DispatchAttemptResult.ACCEPTED, DispatchAttemptResult.CANCELLED);
        mvc.perform(withAuth(get("/api/v1/drivers/me/offers/current"), active.driver()))
                .andExpect(status().isNoContent());
    }

    private ActiveOffer createActiveOffer() {
        TestUser passenger = createPassenger();
        TestUser driver = createDriver(VehicleType.CAR_4);
        double pickupLat = 21.0 + driver.id() * 0.000001;
        double pickupLng = 105.0 + driver.id() * 0.000001;
        DriverProfile profile = driverProfileRepository.findById(driver.id()).orElseThrow();
        profile.setOnline(true);
        profile.setLat(pickupLat);
        profile.setLng(pickupLng);
        profile.setLocationUpdatedAt(Instant.now());
        driverProfileRepository.saveAndFlush(profile);

        User passengerUser = userRepository.findById(passenger.id()).orElseThrow();
        Ride ride = rideRepository.saveAndFlush(new Ride(passengerUser,
                pickupLat, pickupLng, "Pickup", pickupLat + 0.01, pickupLng + 0.01, "Dropoff",
                new BigDecimal("2.81"), BigDecimal.ONE, 38_000L));
        cascadeDispatchService.startDispatch(ride.getId(), pickupLat, pickupLng);
        RideDispatchAttempt offer = attemptRepository.findAll().stream()
                .filter(attempt -> ride.getId().equals(attempt.getRideId()))
                .filter(attempt -> attempt.getResult() == DispatchAttemptResult.PENDING)
                .findFirst().orElseThrow();
        assertThat(offer.getDriverId()).isEqualTo(driver.id());
        return new ActiveOffer(passenger, driver, ride, offer);
    }

    private record ActiveOffer(TestUser passenger, TestUser driver, Ride ride, RideDispatchAttempt offer) {}
}
