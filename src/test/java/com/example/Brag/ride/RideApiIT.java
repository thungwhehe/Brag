package com.example.Brag.ride;

import static org.hamcrest.Matchers.greaterThanOrEqualTo;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.support.IntegrationTestBase;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.User;
import com.example.Brag.user.VehicleType;
import java.math.BigDecimal;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;

/** Kiểm thử tích hợp API chuyến với PostgreSQL thật: ánh xạ entity, ràng buộc FR-29 và hủy chuyến. */
class RideApiIT extends IntegrationTestBase {

    private static final String CREATE_BODY = """
            {"pickup":{"lat":21.005,"lng":105.843,"address":"Cổng Parabol"},
             "dropoff":{"lat":21.0288,"lng":105.8522,"address":"Hồ Hoàn Kiếm"},
             "vehicleType":"CAR_4"}
            """;

    @Autowired
    private RideRepository rideRepository;

    @Test
    void estimate_matchesPostmanContract() throws Exception {
        TestUser khach = createPassenger();

        mvc.perform(withAuth(post("/api/v1/rides/estimate"), khach)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"pickup":{"lat":21.005,"lng":105.843},
                                 "dropoff":{"lat":21.0288,"lng":105.8522},
                                 "vehicleType":"CAR_4"}
                                """))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.distanceKm").value(2.81))
                .andExpect(jsonPath("$.surgeMultiplier").value(greaterThanOrEqualTo(1.0)))
                .andExpect(jsonPath("$.estimatedFare").value(greaterThanOrEqualTo(38000)));
    }

    @Test
    void createRide_persistsAndSecondRideReturns409() throws Exception {
        TestUser khach = createPassenger();
        TestUser taiXe = createDriver(VehicleType.CAR_4);
        DriverProfile profile = driverProfileRepository.findById(taiXe.id()).orElseThrow();
        profile.setOnline(true);
        profile.setLat(21.005);
        profile.setLng(105.843);
        driverProfileRepository.save(profile);

        mvc.perform(withAuth(post("/api/v1/rides"), khach)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(CREATE_BODY))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.status").value("SEARCHING"))
                .andExpect(jsonPath("$.surgeMultiplier").value(greaterThanOrEqualTo(1.0)))
                .andExpect(jsonPath("$.fare").value(greaterThanOrEqualTo(38000)))
                .andExpect(jsonPath("$.searchRadiusKm").value(3));

        mvc.perform(withAuth(post("/api/v1/rides"), khach)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(CREATE_BODY))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("ACTIVE_RIDE_EXISTS"));
    }

    @Test
    void cancelSearchingRide_returnsCancelled() throws Exception {
        TestUser khach = createPassenger();
        User passenger = userRepository.findById(khach.id()).orElseThrow();
        Ride ride = rideRepository.save(new Ride(passenger,
                21.005, 105.843, "Cổng Parabol",
                21.0288, 105.8522, "Hồ Hoàn Kiếm",
                new BigDecimal("2.81"), new BigDecimal("1.0"), 38_000L));

        mvc.perform(withAuth(get("/api/v1/rides/current"), khach))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(ride.getId()));

        mvc.perform(withAuth(post("/api/v1/rides/" + ride.getId() + "/cancel"), khach)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"reason\":\"CHANGED_MIND\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("CANCELLED"))
                .andExpect(jsonPath("$.cancelReason").value("CHANGED_MIND"));
    }
}
