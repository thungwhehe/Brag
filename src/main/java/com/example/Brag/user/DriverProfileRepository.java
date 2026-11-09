package com.example.Brag.user;

import jakarta.persistence.LockModeType;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface DriverProfileRepository
        extends JpaRepository<DriverProfile, Long>, JpaSpecificationExecutor<DriverProfile> {

    /** So trùng biển số giống unique index ux_driver_plate: chữ hoa, bỏ mọi khoảng trắng. */
    @Query(value = "SELECT EXISTS (SELECT 1 FROM driver_profiles"
            + " WHERE upper(replace(vehicle_plate, ' ', '')) = :plate)", nativeQuery = true)
    boolean existsByNormalizedPlate(@Param("plate") String normalizedPlate);

    /**
     * Khóa dòng driver_profiles (SELECT ... FOR UPDATE) trong transaction hiện tại,
     * để thao tác của Admin và việc nhận cuốc của tài xế không chen nhau.
     */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("SELECT p FROM DriverProfile p WHERE p.userId = :userId")
    Optional<DriverProfile> findByIdForUpdate(@Param("userId") Long userId);

    /**
     * Tài xế đang có chuyến chưa kết thúc: current_ride_id còn giá trị, hoặc có ride ở
     * ACCEPTED/ARRIVED/IN_PROGRESS (cùng điều kiện với index ux_rides_active_driver).
     * Viết native vì module user không phụ thuộc entity Ride.
     */
    @Query(value = "SELECT EXISTS (SELECT 1 FROM driver_profiles WHERE user_id = :driverId"
            + " AND current_ride_id IS NOT NULL)"
            + " OR EXISTS (SELECT 1 FROM rides WHERE driver_id = :driverId"
            + " AND status IN ('ACCEPTED', 'ARRIVED', 'IN_PROGRESS'))", nativeQuery = true)
    boolean hasActiveRide(@Param("driverId") Long driverId);
}
