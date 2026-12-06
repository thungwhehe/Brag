package com.example.Brag.dispatch;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.ride.Ride;
import com.example.Brag.ride.RideRepository;
import com.example.Brag.support.IntegrationTestBase;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.VehicleType;
import java.time.Instant;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * Hai khách đặt chuyến cùng chỗ khi chỉ có một tài xế ở gần. Trước đây chuyến thứ hai trả 500 (vi phạm
 * ux_attempt_pending_driver) nhưng vẫn được tạo và kẹt ở SEARCHING. Giờ chuyến thứ hai được tạo bình thường,
 * bỏ qua tài xế đang giữ lời mời và kết thúc NO_DRIVER khi hết ứng viên.
 *
 * <p>Dùng tọa độ ở TP.HCM để không lẫn với tài xế của IT khác (các IT khác dùng tọa độ Hà Nội).
 */
class ConcurrentRideDispatchIT extends IntegrationTestBase {

    private static final double LAT = 10.7769;
    private static final double LNG = 106.7009;

    @Autowired private RideRepository rideRepository;
    @Autowired private JdbcTemplate jdbc;
    @Autowired private ObjectMapper objectMapper;

    @Test
    void secondRideSkipsDriverHoldingFirstOffer() throws Exception {
        TestUser driver = createDriver(VehicleType.CAR_4);
        DriverProfile profile = driverProfileRepository.findById(driver.id()).orElseThrow();
        profile.setOnline(true);
        profile.setLat(LAT + 0.0005);
        profile.setLng(LNG);
        profile.setLocationUpdatedAt(Instant.now());
        driverProfileRepository.saveAndFlush(profile);

        long first = createRide(createPassenger());
        long second = createRide(createPassenger());

        List<String> firstOffers = jdbc.queryForList(
                "SELECT driver_id || ':' || result FROM ride_dispatch_attempts WHERE ride_id = ?", String.class, first);
        assertThat(firstOffers).containsExactly(driver.id() + ":PENDING");
        assertThat(rideRepository.findById(first).map(Ride::getStatus)).hasValue(RideStatus.DISPATCHING);

        assertThat(jdbc.queryForObject("SELECT count(*) FROM ride_dispatch_attempts WHERE ride_id = ?",
                Integer.class, second)).isZero();
        assertThat(rideRepository.findById(second).map(Ride::getStatus)).hasValue(RideStatus.CANCELLED);
    }

    private long createRide(TestUser passenger) throws Exception {
        String body = """
                {"pickup":{"lat":%s,"lng":%s,"address":"Nhà thờ Đức Bà"},
                 "dropoff":{"lat":10.7725,"lng":106.6980,"address":"Chợ Bến Thành"},"vehicleType":"CAR_4"}
                """.formatted(LAT, LNG);
        String response = mvc.perform(withAuth(post("/api/v1/rides")
                        .contentType(MediaType.APPLICATION_JSON).content(body), passenger))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        JsonNode json = objectMapper.readTree(response);
        return json.get("id").asLong();
    }
}
