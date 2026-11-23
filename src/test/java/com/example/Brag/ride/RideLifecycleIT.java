package com.example.Brag.ride;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.dispatch.RideStatus;
import com.example.Brag.support.IntegrationTestBase;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.User;
import com.example.Brag.user.VehicleType;
import java.math.BigDecimal;
import java.time.Instant;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/** Kiểm thử tích hợp vòng đời chuyến và vị trí tài xế với PostgreSQL thật. */
class RideLifecycleIT extends IntegrationTestBase {

    @Autowired
    private RideRepository rideRepository;

    @Test
    void driverLifecycle_updatesStatusesAndReleasesDriver() throws Exception {
        TestUser khach = createPassenger();
        TestUser taiXe = createDriver(VehicleType.CAR_4);
        Ride ride = assignRide(khach, taiXe);
        String path = "/api/v1/rides/" + ride.getId();

        mvc.perform(withAuth(get(path + "/driver-location"), khach))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.driverId").value(taiXe.id()))
                .andExpect(jsonPath("$.stale").value(false));

        mvc.perform(withAuth(post(path + "/arrive"), khach))
                .andExpect(status().isForbidden());

        mvc.perform(withAuth(post(path + "/arrive"), taiXe))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("ARRIVED"));

        mvc.perform(withAuth(post(path + "/start"), taiXe))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("IN_PROGRESS"));

        mvc.perform(withAuth(post(path + "/complete"), taiXe))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("COMPLETED"));

        DriverProfile released = driverProfileRepository.findById(taiXe.id()).orElseThrow();
        assertThat(released.getCurrentRideId()).isNull();
    }

    @Test
    void driverLocation_withoutDriver_returns409() throws Exception {
        TestUser khach = createPassenger();
        User passenger = userRepository.findById(khach.id()).orElseThrow();
        Ride ride = rideRepository.save(new Ride(passenger,
                21.005, 105.843, "Cổng Parabol",
                21.0288, 105.8522, "Hồ Hoàn Kiếm",
                new BigDecimal("2.81"), new BigDecimal("1.0"), 38_000L));

        mvc.perform(withAuth(get("/api/v1/rides/" + ride.getId() + "/driver-location"), khach))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("INVALID_STATE_TRANSITION"));
    }

    private Ride assignRide(TestUser khach, TestUser taiXe) {
        User passenger = userRepository.findById(khach.id()).orElseThrow();
        User driver = userRepository.findById(taiXe.id()).orElseThrow();

        Ride ride = new Ride(passenger, 21.005, 105.843, "Cổng Parabol",
                21.0288, 105.8522, "Hồ Hoàn Kiếm",
                new BigDecimal("2.81"), new BigDecimal("1.0"), 38_000L);
        ride.setDriver(driver);
        ride.setStatus(RideStatus.ACCEPTED);
        ride.setAcceptedAt(Instant.now());
        ride = rideRepository.save(ride);

        DriverProfile profile = driverProfileRepository.findById(taiXe.id()).orElseThrow();
        profile.setCurrentRideId(ride.getId());
        profile.setLat(21.006);
        profile.setLng(105.844);
        profile.setLocationUpdatedAt(Instant.now());
        driverProfileRepository.save(profile);
        return ride;
    }
}
