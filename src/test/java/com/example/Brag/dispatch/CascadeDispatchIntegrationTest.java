package com.example.Brag.dispatch;

import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.DriverProfileRepository;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import com.example.Brag.user.VehicleType;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

@SpringBootTest
@Testcontainers
@Tag("integration")
class CascadeDispatchIntegrationTest {

    // Yêu cầu Docker tự động kéo image PostgreSQL về và chạy
    @Container
    static PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:16")
            .withDatabaseName("brag_test")
            .withUsername("brag")
            .withPassword("brag123");

    // Ép Spring Boot kết nối vào Database của Docker thay vì DB dưới máy
    @DynamicPropertySource
    static void configureProperties(DynamicPropertyRegistry registry) {
        registry.add("spring.datasource.url", postgres::getJdbcUrl);
        registry.add("spring.datasource.username", postgres::getUsername);
        registry.add("spring.datasource.password", postgres::getPassword);
        registry.add("spring.flyway.enabled", () -> "true");
    }

    @Autowired
    private CascadeDispatchService dispatchService;

    @Autowired
    private DriverProfileRepository driverRepository;

    @Autowired
    private UserRepository userRepository;

    @Autowired
    private JdbcTemplate jdbcTemplate;

    @Autowired
    private DriverRejectionRateRepository rejectionRateRepository;

    @Test
    void testFullDatabaseQueryAndDispatchLogic() {
        // 1. CHUẨN BỊ DỮ LIỆU THẬT TRONG DB (Seed data)
        User user = new User("driver@gmail.com", "hash", "Nguyễn Văn A", "0987654321", Role.DRIVER);
        user.setActive(true);
        userRepository.save(user);

        DriverProfile profile = new DriverProfile();
        profile.setUser(user);
        profile.setVehiclePlate("29A-123.45");
        profile.setVehicleType(VehicleType.MOTORBIKE);
        profile.setApproved(true);
        profile.setOnline(true);
        profile.setLat(21.0285);
        profile.setLng(105.8542);
        // currentRideId = null (đang rảnh)
        driverRepository.save(profile);

        // 2. CHẠY THỬ CÂU QUERY JOIN BẢNG CỦA TV1
        List<DriverProfile> availableDrivers = driverRepository.findAvailableDrivers();

        // 3. KIỂM TRA ĐẢM BẢO CÂU SQL KHÔNG LỖI VÀ LẤY ĐÚNG TÀI XẾ
        assertThat(availableDrivers).hasSize(1);
        assertThat(availableDrivers.get(0).getUserId()).isEqualTo(user.getId());
        assertThat(rejectionRateRepository.findSevenDayRejectionRate(user.getId())).isZero();

        // 4. TEST SERVICE
        // Chạy thẳng startDispatch xem có ném ra lỗi (Exception) nào ở Runtime không
        dispatchService.startDispatch(100L, 21.0286, 105.8543);

        System.out.println("Integration Test chạy thành công với PostgreSQL Docker!");
    }

    @Test
    void rejectionRateUsesOnlyFinalizedAttemptsFromTheLastSevenDays() {
        User driver = new User("rate-driver@gmail.com", "hash", "Tài xế kiểm tra", "0987654322", Role.DRIVER);
        userRepository.save(driver);
        User passenger = new User("rate-passenger@gmail.com", "hash", "Khách kiểm tra", "0987654323", Role.PASSENGER);
        userRepository.save(passenger);

        Instant now = Instant.now();
        insertAttempt(passenger.getId(), driver.getId(), "ACCEPTED", now.minusSeconds(300));
        insertAttempt(passenger.getId(), driver.getId(), "REJECTED", now.minusSeconds(200));
        insertAttempt(passenger.getId(), driver.getId(), "TIMEOUT", now.minusSeconds(100));
        insertAttempt(passenger.getId(), driver.getId(), "CANCELLED", now.minusSeconds(50));
        insertAttempt(passenger.getId(), driver.getId(), "REJECTED", now.minusSeconds(8 * 24 * 60 * 60L));

        assertThat(rejectionRateRepository.findSevenDayRejectionRate(driver.getId()))
                .isCloseTo(2.0 / 3.0, org.assertj.core.data.Offset.offset(0.000001));
    }

    private void insertAttempt(Long passengerId, Long driverId, String result, Instant offeredAt) {
        Long rideId = jdbcTemplate.queryForObject("""
                INSERT INTO rides (
                    passenger_id, pickup_lat, pickup_lng, dropoff_lat, dropoff_lng,
                    distance_km, fare, status, cancelled_at
                ) VALUES (?, 0, 0, 0, 0, 0, 0, 'CANCELLED', now())
                RETURNING id
                """, Long.class, passengerId);

        jdbcTemplate.update("""
                INSERT INTO ride_dispatch_attempts (
                    ride_id, driver_id, radius_km, distance_km, score,
                    offered_at, expires_at, result, responded_at
                ) VALUES (?, ?, 3, 1.0, 1.0, ?, ?, ?, ?)
                """,
                rideId,
                driverId,
                Timestamp.from(offeredAt),
                Timestamp.from(offeredAt.plusSeconds(15)),
                result,
                Timestamp.from(offeredAt.plusSeconds(5)));
    }
}
