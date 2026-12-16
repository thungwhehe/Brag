package com.example.Brag.ride;

import com.example.Brag.dispatch.RideStatus;
import jakarta.persistence.LockModeType;
import java.util.Collection;
import java.util.Optional;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface RideRepository extends JpaRepository<Ride, Long> {

    /** FR-29: hành khách đã có chuyến đang hoạt động hay chưa. */
    boolean existsByPassengerIdAndStatusIn(Long passengerId, Collection<RideStatus> statuses);

    /** Chuyến đang hoạt động mới nhất của hành khách, dùng cho GET /rides/current. */
    Optional<Ride> findFirstByPassengerIdAndStatusInOrderByCreatedAtDesc(Long passengerId,
                                                                        Collection<RideStatus> statuses);

    /** Lịch sử chuyến của hành khách, mới nhất trước (FR-03). */
    Page<Ride> findByPassengerId(Long passengerId, Pageable pageable);

    /** Số chuyến đang tìm tài xế (SEARCHING, DISPATCHING), demand cho công thức FR-28. */
    long countByStatusIn(Collection<RideStatus> statuses);

    /** Khóa bản ghi chuyến khi hủy, để hai yêu cầu hủy không chen nhau (UC-13). */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("SELECT r FROM Ride r WHERE r.id = :id")
    Optional<Ride> findByIdForUpdate(@Param("id") Long id);
}
