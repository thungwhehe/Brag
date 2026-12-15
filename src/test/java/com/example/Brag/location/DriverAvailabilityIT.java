package com.example.Brag.location;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.dispatch.RideStatus;
import com.example.Brag.ride.Ride;
import com.example.Brag.ride.RideRepository;
import com.example.Brag.support.IntegrationTestBase;
import com.example.Brag.user.User;
import com.example.Brag.user.VehicleType;
import java.math.BigDecimal;
import java.time.Instant;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;

/** UC-08: bật/tắt Sẵn sàng với PostgreSQL thật. */
class DriverAvailabilityIT extends IntegrationTestBase {

    @Autowired
    private RideRepository rideRepository;

    @Test
    void approvedDriver_togglesOnline() throws Exception {
        TestUser taiXe = createDriver(VehicleType.CAR_4);

        mvc.perform(patch("/api/v1/drivers/me/availability")
                        .header(HttpHeaders.AUTHORIZATION, taiXe.bearer())
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"online\":true}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.online").value(true));

        mvc.perform(patch("/api/v1/drivers/me/availability")
                        .header(HttpHeaders.AUTHORIZATION, taiXe.bearer())
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"online\":false}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.online").value(false));
    }

    @Test
    void unapprovedDriver_cannotGoOnline() throws Exception {
        TestUser taiXe = createUnapprovedDriver();

        mvc.perform(patch("/api/v1/drivers/me/availability")
                        .header(HttpHeaders.AUTHORIZATION, taiXe.bearer())
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"online\":true}"))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("DRIVER_NOT_APPROVED"));
    }

    @Test
    void driverWithActiveRide_cannotGoOffline() throws Exception {
        TestUser taiXe = createDriver(VehicleType.CAR_4);
        TestUser khach = createPassenger();
        User driver = userRepository.findById(taiXe.id()).orElseThrow();
        User passenger = userRepository.findById(khach.id()).orElseThrow();

        Ride ride = new Ride(passenger, 21.005, 105.843, "Cổng Parabol",
                21.0288, 105.8522, "Hồ Hoàn Kiếm",
                new BigDecimal("2.81"), new BigDecimal("1.0"), 38_000L);
        ride.setDriver(driver);
        ride.setStatus(RideStatus.ACCEPTED);
        ride.setAcceptedAt(Instant.now());
        rideRepository.save(ride);

        mvc.perform(patch("/api/v1/drivers/me/availability")
                        .header(HttpHeaders.AUTHORIZATION, taiXe.bearer())
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"online\":false}"))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("USER_HAS_ACTIVE_RIDE"));
    }
}
