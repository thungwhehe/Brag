package com.example.Brag.carpool;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.error.ErrorCodes;
import com.example.Brag.common.web.PageResponse;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import java.time.Instant;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.data.domain.PageRequest;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class CarpoolBookingService {
    private final CarpoolTripRepository trips;
    private final CarpoolBookingRepository bookings;
    private final UserRepository users;
    private final ApplicationEventPublisher events;

    public CarpoolBookingService(CarpoolTripRepository trips, CarpoolBookingRepository bookings,
                                 UserRepository users, ApplicationEventPublisher events) {
        this.trips = trips;
        this.bookings = bookings;
        this.users = users;
        this.events = events;
    }

    @Transactional(readOnly = true)
    public PageResponse<CarpoolTripResponse> listTrips(String origin, String destination, int page, int size) {
        return PageResponse.of(trips.findOpenTrips(CarpoolTripStatus.OPEN, Instant.now(),
                normalize(origin), normalize(destination), PageRequest.of(Math.max(page, 0), Math.clamp(size, 1, 100))),
                this::tripResponse);
    }

    @Transactional(readOnly = true)
    public PageResponse<CarpoolTripResponse> myTrips(long driverId, int page, int size) {
        return PageResponse.of(trips.findByDriverIdOrderByDepartureTimeDesc(driverId,
                PageRequest.of(Math.max(page, 0), Math.clamp(size, 1, 100))), this::tripResponse);
    }

    @Transactional(readOnly = true)
    public PageResponse<CarpoolMyBookingResponse> myBookings(long passengerId, int page, int size) {
        User passenger = users.findById(passengerId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy hành khách"));
        return PageResponse.of(bookings.findByPassengerIdOrderByCreatedAtDesc(passengerId,
                PageRequest.of(Math.max(page, 0), Math.clamp(size, 1, 100))),
                booking -> CarpoolMyBookingResponse.from(booking, passenger, tripResponse(booking.getTrip())));
    }

    @Transactional(readOnly = true)
    public CarpoolTripResponse getTrip(long tripId) {
        return tripResponse(trips.findById(tripId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy chuyến ghép")));
    }

    @Transactional
    public CarpoolBookingResponse book(long tripId, long passengerId, CreateCarpoolBookingRequest request) {
        // Khóa được giữ đến commit, bao phủ cả kiểm tra trùng và cập nhật số chỗ.
        CarpoolTrip trip = trips.findByIdForUpdate(tripId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy chuyến ghép"));
        if (trip.getStatus() != CarpoolTripStatus.OPEN) {
            throw ApiException.conflict(ErrorCodes.TRIP_NOT_OPEN, "Chuyến đã đầy hoặc đã bắt đầu");
        }
        if (!trip.getDepartureTime().isAfter(Instant.now())) {
            throw ApiException.conflict(ErrorCodes.TRIP_DEPARTED, "Chuyến đã đến giờ khởi hành");
        }
        if (trip.getAvailableSeats() < request.seats()) {
            throw ApiException.conflict(ErrorCodes.NOT_ENOUGH_SEATS, "Chuyến chỉ còn " + trip.getAvailableSeats() + " chỗ");
        }
        if (bookings.existsByTrip_IdAndPassengerIdAndStatusNot(tripId, passengerId, CarpoolBookingStatus.CANCELLED)) {
            throw ApiException.conflict(ErrorCodes.ALREADY_BOOKED, "Bạn đã đặt chỗ trên chuyến này");
        }
        User passenger = users.findById(passengerId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy hành khách"));
        CarpoolLocationRequest pickup = request.pickup();
        trip.reserveSeats(request.seats());
        CarpoolBooking booking = bookings.save(new CarpoolBooking(trip, passengerId, request.seats().shortValue(),
                pickup.text().trim(), pickup.lat().doubleValue(), pickup.lng().doubleValue()));
        CarpoolBookingResponse response = CarpoolBookingResponse.from(booking, passenger);
        events.publishEvent(new CarpoolBookingConfirmedEvent(booking.getId(), tripId, passengerId, trip.getDriverId()));
        return response;
    }

    private CarpoolTripResponse tripResponse(CarpoolTrip trip) {
        return CarpoolTripResponse.from(trip, trips.findDriverSummaryById(trip.getDriverId())
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy hồ sơ tài xế")));
    }

    private static String normalize(String value) {
        return value == null || value.isBlank() ? null : value.trim();
    }
}
