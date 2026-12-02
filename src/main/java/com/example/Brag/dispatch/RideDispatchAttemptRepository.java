package com.example.Brag.dispatch;

import jakarta.persistence.LockModeType;
import java.util.List;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface RideDispatchAttemptRepository extends JpaRepository<RideDispatchAttempt, Long> {

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("SELECT a FROM RideDispatchAttempt a"
            + " WHERE a.rideId = :rideId AND a.driverId = :driverId AND a.result = :result")
    Optional<RideDispatchAttempt> findForUpdate(@Param("rideId") Long rideId,
                                                @Param("driverId") Long driverId,
                                                @Param("result") DispatchAttemptResult result);

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("SELECT a FROM RideDispatchAttempt a WHERE a.rideId = :rideId AND a.result = :result")
    List<RideDispatchAttempt> findAllForUpdate(@Param("rideId") Long rideId,
                                               @Param("result") DispatchAttemptResult result);

    @Modifying
    @Query("UPDATE RideDispatchAttempt a SET a.result = :cancelled"
            + " WHERE a.rideId = :rideId AND a.result = :pending")
    int cancelPending(@Param("rideId") Long rideId,
                      @Param("pending") DispatchAttemptResult pending,
                      @Param("cancelled") DispatchAttemptResult cancelled);
}
