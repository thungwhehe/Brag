package com.example.Brag.user;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface DriverProfileRepository
        extends JpaRepository<DriverProfile, Long>, JpaSpecificationExecutor<DriverProfile> {

    /** So trùng biển số giống unique index ux_driver_plate: chữ hoa, bỏ mọi khoảng trắng. */
    @Query(value = "SELECT EXISTS (SELECT 1 FROM driver_profiles"
            + " WHERE upper(replace(vehicle_plate, ' ', '')) = :plate)", nativeQuery = true)
    boolean existsByNormalizedPlate(@Param("plate") String normalizedPlate);
}
