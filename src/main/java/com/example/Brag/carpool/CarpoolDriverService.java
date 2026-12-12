package com.example.Brag.carpool;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.error.ErrorCodes;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import java.time.Clock;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.function.Function;
import java.util.stream.Collectors;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** UC-20, UC-21: tài xế quản lý khách và vòng đời chuyến ghép của mình. */
@Service
public class CarpoolDriverService {
    private final CarpoolTripRepository trips;
    private final CarpoolBookingRepository bookings;
    private final UserRepository users;
    private final Clock clock;

    public CarpoolDriverService(CarpoolTripRepository trips, CarpoolBookingRepository bookings,
                                UserRepository users, Clock clock) {
        this.trips = trips;
        this.bookings = bookings;
        this.users = users;
        this.clock = clock;
    }

    @Transactional(readOnly = true)
    public List<CarpoolBookingResponse> listBookings(long tripId, long driverId) {
        requireOwner(trips.findById(tripId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy chuyến ghép")), driverId);
        List<CarpoolBooking> active = bookings.findByTrip_IdAndStatusNotOrderByCreatedAtAscIdAsc(
                tripId, CarpoolBookingStatus.CANCELLED);
        Map<Long, User> passengers = users.findAllById(active.stream()
                        .map(CarpoolBooking::getPassengerId).distinct().toList())
                .stream().collect(Collectors.toMap(User::getId, Function.identity()));
        return active.stream().map(booking -> CarpoolBookingResponse.from(booking,
                passengers.get(booking.getPassengerId()))).toList();
    }

    @Transactional
    public CarpoolTripResponse start(long tripId, long driverId) {
        CarpoolTrip trip = lockOwnedTrip(tripId, driverId);
        if (trip.getStatus() != CarpoolTripStatus.OPEN && trip.getStatus() != CarpoolTripStatus.FULL) {
            throw invalidState("Chỉ có thể bắt đầu chuyến OPEN hoặc FULL");
        }
        trip.start(Instant.now(clock));
        return tripResponse(trip);
    }

    @Transactional
    public CarpoolBookingResponse pickUp(long bookingId, long driverId) {
        long tripId = bookings.findTripIdById(bookingId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy đặt chỗ"));
        // Cùng thứ tự khóa trip trước booking với book/start/complete. Đọc booking sau khi có khóa.
        CarpoolTrip trip = lockOwnedTrip(tripId, driverId);
        if (trip.getStatus() != CarpoolTripStatus.IN_PROGRESS) {
            throw invalidState("Chỉ được đón khách khi chuyến đang diễn ra");
        }
        CarpoolBooking booking = bookings.findById(bookingId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy đặt chỗ"));
        if (booking.getStatus() != CarpoolBookingStatus.CONFIRMED) {
            throw invalidState("Chỉ được đón khách có đặt chỗ CONFIRMED");
        }
        User passenger = users.findById(booking.getPassengerId())
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy hành khách"));
        booking.pickUp(Instant.now(clock));
        return CarpoolBookingResponse.from(booking, passenger);
    }

    @Transactional
    public CarpoolTripResponse complete(long tripId, long driverId) {
        CarpoolTrip trip = lockOwnedTrip(tripId, driverId);
        if (trip.getStatus() != CarpoolTripStatus.IN_PROGRESS) {
            throw invalidState("Chỉ có thể hoàn thành chuyến đang diễn ra");
        }
        trip.complete(Instant.now(clock));
        // Booking của khách không lên xe giữ CONFIRMED theo hợp đồng Postman.
        return tripResponse(trip);
    }

    private CarpoolTrip lockOwnedTrip(long tripId, long driverId) {
        CarpoolTrip trip = trips.findByIdForUpdate(tripId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy chuyến ghép"));
        requireOwner(trip, driverId);
        return trip;
    }

    private static void requireOwner(CarpoolTrip trip, long driverId) {
        if (trip.getDriverId() != driverId) {
            throw ApiException.forbidden("Bạn không phải tài xế của chuyến này");
        }
    }

    private CarpoolTripResponse tripResponse(CarpoolTrip trip) {
        return CarpoolTripResponse.from(trip, trips.findDriverSummaryById(trip.getDriverId())
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy hồ sơ tài xế")));
    }

    private static ApiException invalidState(String message) {
        return ApiException.conflict(ErrorCodes.INVALID_STATE_TRANSITION, message);
    }
}
