package com.example.Brag.carpool;

import java.time.Instant;
import java.util.Optional;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import jakarta.persistence.LockModeType;

public interface CarpoolTripRepository extends JpaRepository<CarpoolTrip, Long> {

    Page<CarpoolTrip> findByStatusAndDepartureTimeAfterOrderByDepartureTimeAsc(
            CarpoolTripStatus status, Instant departureAfter, Pageable pageable);

    @Query("""
            select t from CarpoolTrip t
            where t.status = :status and t.departureTime > :now
              and (:origin is null or lower(t.originText) like lower(concat('%', cast(:origin as String), '%')))
              and (:destination is null or lower(t.destinationText) like lower(concat('%', cast(:destination as String), '%')))
            order by t.departureTime asc, t.id asc
            """)
    Page<CarpoolTrip> findOpenTrips(@Param("status") CarpoolTripStatus status, @Param("now") Instant now,
                                   @Param("origin") String origin, @Param("destination") String destination,
                                   Pageable pageable);

    Page<CarpoolTrip> findByDriverIdOrderByDepartureTimeDesc(Long driverId, Pageable pageable);

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select trip from CarpoolTrip trip where trip.id = :tripId")
    Optional<CarpoolTrip> findByIdForUpdate(@Param("tripId") Long tripId);

    @Query(value = """
            SELECT u.id AS "id",
                   u.full_name AS "fullName",
                   u.phone AS "phone",
                   dp.vehicle_plate AS "vehiclePlate",
                   dp.vehicle_type AS "vehicleType",
                   dp.is_approved AS "approved"
            FROM users u
            JOIN driver_profiles dp ON dp.user_id = u.id
            WHERE u.id = :driverId
            """, nativeQuery = true)
    Optional<DriverSummaryProjection> findDriverSummaryById(@Param("driverId") Long driverId);

    interface DriverSummaryProjection {
        Long getId();

        String getFullName();

        String getPhone();

        String getVehiclePlate();

        String getVehicleType();

        Boolean getApproved();
    }
}
