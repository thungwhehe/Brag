package com.example.Brag.notification;

import static org.hamcrest.Matchers.contains;
import static org.hamcrest.Matchers.containsString;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.support.IntegrationTestBase;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.VehicleType;
import java.time.Instant;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import tools.jackson.databind.ObjectMapper;

/**
 * Thông báo theo vòng đời chuyến, chạy hết luồng thật qua REST: đặt chuyến → Cascade mời → nhận cuốc →
 * tới điểm đón → đón khách → hoàn thành; hủy sau khi đã có tài xế; hết tài xế.
 *
 * <p>Mỗi test dùng một vùng tọa độ riêng ở miền Trung để không lẫn tài xế của IT khác (dùng Hà Nội, TP.HCM).
 */
class RideNotificationIT extends IntegrationTestBase {

    @Autowired private ObjectMapper objectMapper;

    @Test
    void fullRide_notifiesPassengerOnAcceptArriveComplete() throws Exception {
        double lat = 16.0544;
        double lng = 108.2022; // Đà Nẵng
        TestUser driver = onlineDriverAt(lat, lng);
        String plate = driverProfileRepository.findById(driver.id()).orElseThrow().getVehiclePlate();
        TestUser passenger = createPassenger();

        long rideId = createRide(passenger, lat, lng);
        driverAction(driver, rideId, "accept");
        driverAction(driver, rideId, "arrive");
        driverAction(driver, rideId, "start");
        driverAction(driver, rideId, "complete");

        mvc.perform(withAuth(get("/api/v1/notifications"), passenger))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content[*].type")
                        .value(contains("RIDE_COMPLETED", "RIDE_DRIVER_ARRIVED", "RIDE_ACCEPTED")))
                .andExpect(jsonPath("$.content[0].body").value(containsString("đ. Cảm ơn bạn")))
                .andExpect(jsonPath("$.content[1].body").value(containsString("tại Cầu Rồng")))
                .andExpect(jsonPath("$.content[2].title").value("Tài xế đã nhận chuyến"))
                .andExpect(jsonPath("$.content[2].body").value(containsString(plate)))
                .andExpect(jsonPath("$.content[2].refType").value("RIDE"))
                .andExpect(jsonPath("$.content[2].refId").value(rideId));
        // Tài xế không nhận thông báo vòng đời của chính chuyến mình chạy
        mvc.perform(withAuth(get("/api/v1/notifications/unread-count"), driver))
                .andExpect(jsonPath("$.count").value(0));
    }

    @Test
    void passengerCancelsAfterAccept_notifiesDriver() throws Exception {
        double lat = 15.8801;
        double lng = 108.3380; // Hội An
        TestUser driver = onlineDriverAt(lat, lng);
        TestUser passenger = createPassenger();

        long rideId = createRide(passenger, lat, lng);
        driverAction(driver, rideId, "accept");
        mvc.perform(withAuth(post("/api/v1/rides/{id}/cancel", rideId).contentType(MediaType.APPLICATION_JSON)
                        .content("{\"reason\":\"CHANGED_MIND\"}"), passenger))
                .andExpect(status().isOk());

        mvc.perform(withAuth(get("/api/v1/notifications"), driver))
                .andExpect(jsonPath("$.content[*].type").value(contains("RIDE_CANCELLED")))
                .andExpect(jsonPath("$.content[0].title").value("Khách đã hủy chuyến"))
                .andExpect(jsonPath("$.content[0].refId").value(rideId));
        mvc.perform(withAuth(get("/api/v1/notifications"), passenger))
                .andExpect(jsonPath("$.content[*].type").value(contains("RIDE_ACCEPTED")));
    }

    @Test
    void noDriverNearby_notifiesPassenger() throws Exception {
        TestUser passenger = createPassenger();

        long rideId = createRide(passenger, 16.4637, 107.5909); // Huế, không có tài xế nào

        mvc.perform(withAuth(get("/api/v1/notifications"), passenger))
                .andExpect(jsonPath("$.content[*].type").value(contains("RIDE_NO_DRIVER")))
                .andExpect(jsonPath("$.content[0].title").value("Không tìm thấy tài xế"))
                .andExpect(jsonPath("$.content[0].refId").value(rideId));
    }

    private TestUser onlineDriverAt(double lat, double lng) {
        TestUser driver = createDriver(VehicleType.CAR_4);
        DriverProfile profile = driverProfileRepository.findById(driver.id()).orElseThrow();
        profile.setOnline(true);
        profile.setLat(lat + 0.0005);
        profile.setLng(lng);
        profile.setLocationUpdatedAt(Instant.now());
        driverProfileRepository.saveAndFlush(profile);
        return driver;
    }

    private long createRide(TestUser passenger, double lat, double lng) throws Exception {
        String body = """
                {"pickup":{"lat":%s,"lng":%s,"address":"Cầu Rồng"},
                 "dropoff":{"lat":%s,"lng":%s,"address":"Bãi biển"},"vehicleType":"CAR_4"}
                """.formatted(lat, lng, lat + 0.01, lng + 0.01);
        String response = mvc.perform(withAuth(post("/api/v1/rides")
                        .contentType(MediaType.APPLICATION_JSON).content(body), passenger))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        return objectMapper.readTree(response).get("id").asLong();
    }

    private void driverAction(TestUser driver, long rideId, String action) throws Exception {
        mvc.perform(withAuth(post("/api/v1/rides/{id}/" + action, rideId), driver))
                .andExpect(status().isOk());
    }
}
