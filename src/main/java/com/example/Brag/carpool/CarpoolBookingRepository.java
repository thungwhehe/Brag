package com.example.Brag.carpool;

import java.util.List;
import java.util.Optional;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface CarpoolBookingRepository extends JpaRepository<CarpoolBooking, Long> {

    List<CarpoolBooking> findByTrip_IdOrderByCreatedAtAsc(Long tripId);

    List<CarpoolBooking> findByTrip_IdAndStatusNotOrderByCreatedAtAscIdAsc(
            Long tripId, CarpoolBookingStatus excludedStatus);

    // Chỉ đọc mã chuyến trước khi khóa, tránh nạp entity booking cũ vào persistence context.
    @Query("select b.trip.id from CarpoolBooking b where b.id = :bookingId")
    Optional<Long> findTripIdById(@Param("bookingId") long bookingId);

    Page<CarpoolBooking> findByPassengerIdOrderByCreatedAtDesc(Long passengerId, Pageable pageable);

    boolean existsByTrip_IdAndPassengerIdAndStatusNot(
            Long tripId, Long passengerId, CarpoolBookingStatus excludedStatus);
}
