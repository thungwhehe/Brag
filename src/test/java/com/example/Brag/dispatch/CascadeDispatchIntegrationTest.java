package com.example.Brag.dispatch;

import com.example.Brag.support.IntegrationTestBase;
import com.example.Brag.ride.Ride;
import com.example.Brag.ride.RideRepository;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.DriverProfileRepository;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.VehicleType;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.jdbc.core.JdbcTemplate;

import java.sql.Timestamp;
import java.time.Instant;
import java.math.BigDecimal;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Cascade Dispatch với PostgreSQL thật: query ứng viên và tỉ lệ từ chối 7 ngày.
 * Chạy bằng {@code ./gradlew integrationTest} (cần Docker, xem {@link IntegrationTestBase}).
 */
class CascadeDispatchIntegrationTest extends IntegrationTestBase {

    @Autowired
    private CascadeDispatchService dispatchService;

    @Autowired
    private DriverProfileRepository driverRepository;

    @Autowired
    private JdbcTemplate jdbcTemplate;

    @Autowired
    private DriverRejectionRateRepository rejectionRateRepository;

    @Autowired
    private RideRepository rideRepository;

    @Autowired
    private RideDispatchAttemptRepository attemptRepository;

    @Test
    void testFullDatabaseQueryAndDispatchLogic() {
        // 1. CHUẨN BỊ DỮ LIỆU THẬT TRONG DB (Seed data)
        User user = new User(uniqueEmail("dispatch-driver"), "hash", "Nguyễn Văn A", "0987654321", Role.DRIVER);
        user.setActive(true);
        userRepository.save(user);

        DriverProfile profile = new DriverProfile();
        profile.setUser(user);
        profile.setVehiclePlate(uniquePlate());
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
        // DB dùng chung với các IT khác nên chỉ kiểm tra tài xế vừa tạo có trong danh sách
        assertThat(availableDrivers).extracting(DriverProfile::getUserId).contains(user.getId());
        assertThat(rejectionRateRepository.findSevenDayRejectionRate(user.getId())).isZero();

        // 4. TEST SERVICE end-to-end: first invite persists the transition and offer row.
        TestUser passenger = createPassenger();
        User passengerEntity = userRepository.findById(passenger.id()).orElseThrow();
        Ride ride = new Ride(passengerEntity, 21.0286, 105.8543, "Pickup",
                21.03, 105.86, "Dropoff", new BigDecimal("1.2"), new BigDecimal("1.0"), 18_000L);
        ride = rideRepository.saveAndFlush(ride);
        Long rideId = ride.getId();

        dispatchService.startDispatch(rideId, 21.0286, 105.8543);

        Ride persistedRide = rideRepository.findById(rideId).orElseThrow();
        assertThat(persistedRide.getStatus()).isEqualTo(RideStatus.DISPATCHING);
        assertThat(attemptRepository.findAll()).filteredOn(attempt -> rideId.equals(attempt.getRideId()))
                .singleElement()
                .satisfies(attempt -> {
                    assertThat(attempt.getDriverId()).isEqualTo(user.getId());
                    assertThat(attempt.getResult()).isEqualTo(DispatchAttemptResult.PENDING);
                    assertThat(attempt.getExpiresAt()).isAfter(attempt.getOfferedAt());
                });

    }

    @Test
    void rejectionRateUsesOnlyFinalizedAttemptsFromTheLastSevenDays() {
        User driver = new User(uniqueEmail("rate-driver"), "hash", "Tài xế kiểm tra", "0987654322", Role.DRIVER);
        userRepository.save(driver);
        User passenger = new User(uniqueEmail("rate-passenger"), "hash", "Khách kiểm tra", "0987654323", Role.PASSENGER);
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
