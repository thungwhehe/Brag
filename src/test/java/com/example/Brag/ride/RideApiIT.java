package com.example.Brag.ride;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.support.IntegrationTestBase;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;

/** Kiểm thử tích hợp API chuyến với PostgreSQL thật: ánh xạ entity và ràng buộc FR-29. */
class RideApiIT extends IntegrationTestBase {

    private static final String CREATE_BODY = """
            {"pickup":{"lat":21.005,"lng":105.843,"address":"Cổng Parabol"},
             "dropoff":{"lat":21.0288,"lng":105.8522,"address":"Hồ Hoàn Kiếm"},
             "vehicleType":"CAR_4"}
            """;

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
                .andExpect(jsonPath("$.estimatedFare").value(38000));
    }

    @Test
    void createRide_persistsAndSecondRideReturns409() throws Exception {
        TestUser khach = createPassenger();

        mvc.perform(withAuth(post("/api/v1/rides"), khach)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(CREATE_BODY))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.status").value("SEARCHING"))
                .andExpect(jsonPath("$.fare").value(38000))
                .andExpect(jsonPath("$.searchRadiusKm").value(3));

        mvc.perform(withAuth(post("/api/v1/rides"), khach)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(CREATE_BODY))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("ACTIVE_RIDE_EXISTS"));
    }
}
