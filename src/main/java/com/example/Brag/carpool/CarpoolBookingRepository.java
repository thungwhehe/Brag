package com.example.Brag.carpool;

import java.util.List;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;

public interface CarpoolBookingRepository extends JpaRepository<CarpoolBooking, Long> {

    List<CarpoolBooking> findByTrip_IdOrderByCreatedAtAsc(Long tripId);

    Page<CarpoolBooking> findByPassengerIdOrderByCreatedAtDesc(Long passengerId, Pageable pageable);

    boolean existsByTrip_IdAndPassengerIdAndStatusNot(
            Long tripId, Long passengerId, CarpoolBookingStatus excludedStatus);
}
