package com.example.Brag.ride;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.dispatch.RideStatus;
import com.example.Brag.support.IntegrationTestBase;
import com.example.Brag.user.User;
import com.example.Brag.user.VehicleType;
import java.math.BigDecimal;
import java.time.Instant;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;

/** FR-03: lịch sử chuyến của hành khách với PostgreSQL thật. */
class RideHistoryIT extends IntegrationTestBase {

    @Autowired
    private RideRepository rideRepository;

    @Test
    void history_returnsOnlyThePassengersRides() throws Exception {
        TestUser khach = createPassenger();
        TestUser khachKhac = createPassenger();
        TestUser taiXe = createDriver(VehicleType.CAR_4);

        User passenger = userRepository.findById(khach.id()).orElseThrow();
        User driver = userRepository.findById(taiXe.id()).orElseThrow();
        saveCompletedRide(passenger, driver);
        saveCancelledRide(passenger);

        mvc.perform(get("/api/v1/rides/history?page=0&size=10")
                        .header(HttpHeaders.AUTHORIZATION, khach.bearer()))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content.length()").value(2))
                .andExpect(jsonPath("$.page").value(0))
                .andExpect(jsonPath("$.size").value(10))
                .andExpect(jsonPath("$.totalElements").value(2));

        mvc.perform(get("/api/v1/rides/history?page=0&size=10")
                        .header(HttpHeaders.AUTHORIZATION, khachKhac.bearer()))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content.length()").value(0))
                .andExpect(jsonPath("$.totalElements").value(0));
    }

    private void saveCompletedRide(User passenger, User driver) {
        Ride ride = new Ride(passenger, 21.005, 105.843, "Cổng Parabol",
                21.0288, 105.8522, "Hồ Hoàn Kiếm",
                new BigDecimal("2.81"), new BigDecimal("1.0"), 38_000L);
        ride.setDriver(driver);
        ride.setStatus(RideStatus.COMPLETED);
        ride.setAcceptedAt(Instant.now());
        ride.setCompletedAt(Instant.now());
        rideRepository.save(ride);
    }

    private void saveCancelledRide(User passenger) {
        Ride ride = new Ride(passenger, 21.005, 105.843, "Cổng Parabol",
                21.0288, 105.8522, "Hồ Hoàn Kiếm",
                new BigDecimal("2.81"), new BigDecimal("1.0"), 38_000L);
        ride.setStatus(RideStatus.CANCELLED);
        ride.setCancelReason("CHANGED_MIND");
        ride.setCancelledAt(Instant.now());
        rideRepository.save(ride);
    }
}
