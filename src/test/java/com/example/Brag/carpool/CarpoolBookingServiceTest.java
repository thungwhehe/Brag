package com.example.Brag.carpool;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import java.math.BigDecimal;
import java.time.Instant;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.context.ApplicationEventPublisher;

@ExtendWith(MockitoExtension.class)
class CarpoolBookingServiceTest {
    @Mock CarpoolTripRepository trips;
    @Mock CarpoolBookingRepository bookings;
    @Mock UserRepository users;
    @Mock ApplicationEventPublisher events;
    CarpoolBookingService service;

    @BeforeEach void setup() { service = new CarpoolBookingService(trips, bookings, users, events); }

    @Test void bookingAllSeatsMakesTripFull() {
        CarpoolTrip trip = trip(Instant.now().plusSeconds(3600), 2);
        when(trips.findByIdForUpdate(1L)).thenReturn(Optional.of(trip));
        when(users.findById(2L)).thenReturn(Optional.of(new User("a@b.vn", "x", "Khách", "0900000000", Role.PASSENGER)));
        when(bookings.save(any())).thenAnswer(inv -> inv.getArgument(0));
        CarpoolBookingResponse response = service.book(1L, 2L, request(2));
        assertThat(response.status()).isEqualTo(CarpoolBookingStatus.CONFIRMED);
        assertThat(response.totalPrice()).isEqualTo(200L);
        assertThat(trip.getAvailableSeats()).isZero();
        assertThat(trip.getStatus()).isEqualTo(CarpoolTripStatus.FULL);
        verify(events).publishEvent(any(CarpoolBookingConfirmedEvent.class));
    }

    @Test void closedTripIsRejected() {
        CarpoolTrip trip = trip(Instant.now().plusSeconds(3600), 1);
        trip.reserveSeats(1);
        when(trips.findByIdForUpdate(1L)).thenReturn(Optional.of(trip));
        expectCode("TRIP_NOT_OPEN", request(1));
    }

    @Test void departedTripIsRejected() {
        when(trips.findByIdForUpdate(1L)).thenReturn(Optional.of(trip(Instant.now().minusSeconds(1), 2)));
        expectCode("TRIP_DEPARTED", request(1));
    }

    @Test void insufficientSeatsAreRejected() {
        when(trips.findByIdForUpdate(1L)).thenReturn(Optional.of(trip(Instant.now().plusSeconds(3600), 1)));
        expectCode("NOT_ENOUGH_SEATS", request(2));
    }

    @Test void duplicateBookingIsRejected() {
        when(trips.findByIdForUpdate(1L)).thenReturn(Optional.of(trip(Instant.now().plusSeconds(3600), 2)));
        when(bookings.existsByTrip_IdAndPassengerIdAndStatusNot(1L, 2L, CarpoolBookingStatus.CANCELLED)).thenReturn(true);
        expectCode("ALREADY_BOOKED", request(1));
    }

    private void expectCode(String code, CreateCarpoolBookingRequest request) {
        assertThatThrownBy(() -> service.book(1L, 2L, request))
                .isInstanceOfSatisfying(ApiException.class, ex -> assertThat(ex.getCode()).isEqualTo(code));
        verify(bookings, never()).save(any());
        verify(events, never()).publishEvent(any(Object.class));
    }

    static CarpoolTrip trip(Instant departure, int seats) {
        return new CarpoolTrip(5L, "Đi", 21, 105, "Đến", 22, 106, departure, (short) seats, 100L);
    }
    static CreateCarpoolBookingRequest request(int seats) {
        return new CreateCarpoolBookingRequest(seats,
                new CarpoolLocationRequest("Điểm đón", BigDecimal.valueOf(21), BigDecimal.valueOf(105)));
    }
}
