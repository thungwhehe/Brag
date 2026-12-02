package com.example.Brag.carpool;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.EnumSource;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.test.util.ReflectionTestUtils;

@ExtendWith(MockitoExtension.class)
class CarpoolDriverServiceTest {
    private static final Instant NOW = Instant.parse("2026-11-22T02:00:00Z");
    @Mock CarpoolTripRepository trips;
    @Mock CarpoolBookingRepository bookings;
    @Mock UserRepository users;
    private CarpoolDriverService service;
    private CarpoolTrip trip;

    @BeforeEach
    void setUp() {
        service = new CarpoolDriverService(trips, bookings, users, Clock.fixed(NOW, ZoneOffset.UTC));
        trip = new CarpoolTrip(5, "Đi", 21, 105, "Đến", 22, 106,
                NOW.plusSeconds(3600), (short) 2, 120_000);
    }

    @ParameterizedTest
    @EnumSource(value = CarpoolTripStatus.class, names = {"OPEN", "FULL"})
    void startsOpenOrFullTripAndRecordsTime(CarpoolTripStatus status) {
        lockedTrip(status);
        when(trips.findDriverSummaryById(5L)).thenReturn(Optional.of(driverSummary()));
        assertThat(service.start(3, 5).status()).isEqualTo(CarpoolTripStatus.IN_PROGRESS);
        assertThat(trip.getStartedAt()).isEqualTo(NOW);
        assertThat(trip.getAvailableSeats()).isEqualTo((short) 2);
        assertThat(trip.getCompletedAt()).isNull();
    }

    @ParameterizedTest
    @EnumSource(value = CarpoolTripStatus.class, names = {"IN_PROGRESS", "COMPLETED", "CANCELLED"})
    void rejectsInvalidStartWithoutChangingTrip(CarpoolTripStatus status) {
        lockedTrip(status);
        assertCode(() -> service.start(3, 5), "INVALID_STATE_TRANSITION");
        assertThat(trip.getStatus()).isEqualTo(status);
        assertThat(trip.getStartedAt()).isNull();
    }

    @Test
    void completesRunningTripAndRecordsTime() {
        lockedTrip(CarpoolTripStatus.IN_PROGRESS);
        when(trips.findDriverSummaryById(5L)).thenReturn(Optional.of(driverSummary()));
        assertThat(service.complete(3, 5).status()).isEqualTo(CarpoolTripStatus.COMPLETED);
        assertThat(trip.getCompletedAt()).isEqualTo(NOW);
    }

    @ParameterizedTest
    @EnumSource(value = CarpoolTripStatus.class, names = {"OPEN", "FULL", "COMPLETED", "CANCELLED"})
    void rejectsInvalidComplete(CarpoolTripStatus status) {
        lockedTrip(status);
        assertCode(() -> service.complete(3, 5), "INVALID_STATE_TRANSITION");
        assertThat(trip.getCompletedAt()).isNull();
    }

    @Test
    void missingTripReturns404() {
        when(trips.findByIdForUpdate(3L)).thenReturn(Optional.empty());
        assertCode(() -> service.start(3, 5), "NOT_FOUND");
    }

    @Test
    void otherDriverCannotChangeTrip() {
        lockedTrip(CarpoolTripStatus.OPEN);
        assertCode(() -> service.start(3, 99), "FORBIDDEN");
        assertThat(trip.getStatus()).isEqualTo(CarpoolTripStatus.OPEN);
    }

    @Test
    void missingBookingReturns404() {
        when(bookings.findTripIdById(7L)).thenReturn(Optional.empty());
        assertCode(() -> service.pickUp(7, 5), "NOT_FOUND");
    }

    @Test
    void picksUpConfirmedBookingAtServerTime() {
        CarpoolBooking booking = booking(CarpoolBookingStatus.CONFIRMED);
        when(users.findById(2L)).thenReturn(Optional.of(mock(User.class)));
        assertThat(service.pickUp(7, 5).status()).isEqualTo(CarpoolBookingStatus.PICKED_UP);
        assertThat(booking.getPickedUpAt()).isEqualTo(NOW);
        assertThat(trip.getAvailableSeats()).isEqualTo((short) 2);
    }

    @ParameterizedTest
    @EnumSource(value = CarpoolBookingStatus.class, names = {"PICKED_UP", "CANCELLED"})
    void rejectsRepeatedOrCancelledPickup(CarpoolBookingStatus status) {
        CarpoolBooking booking = booking(status);
        assertCode(() -> service.pickUp(7, 5), "INVALID_STATE_TRANSITION");
        assertThat(booking.getStatus()).isEqualTo(status);
    }

    @ParameterizedTest
    @EnumSource(value = CarpoolTripStatus.class, names = {"OPEN", "FULL", "COMPLETED", "CANCELLED"})
    void pickupRequiresRunningTrip(CarpoolTripStatus status) {
        when(bookings.findTripIdById(7L)).thenReturn(Optional.of(3L));
        lockedTrip(status);
        assertCode(() -> service.pickUp(7, 5), "INVALID_STATE_TRANSITION");
        verify(bookings, never()).findById(7L);
    }

    private void lockedTrip(CarpoolTripStatus status) {
        ReflectionTestUtils.setField(trip, "status", status);
        when(trips.findByIdForUpdate(3L)).thenReturn(Optional.of(trip));
    }

    private CarpoolBooking booking(CarpoolBookingStatus status) {
        when(bookings.findTripIdById(7L)).thenReturn(Optional.of(3L));
        lockedTrip(CarpoolTripStatus.IN_PROGRESS);
        CarpoolBooking booking = new CarpoolBooking(trip, 2, (short) 1, "Cổng trường", 21, 105);
        ReflectionTestUtils.setField(booking, "status", status);
        when(bookings.findById(7L)).thenReturn(Optional.of(booking));
        return booking;
    }

    private static CarpoolTripRepository.DriverSummaryProjection driverSummary() {
        return mock(CarpoolTripRepository.DriverSummaryProjection.class);
    }

    private static void assertCode(Runnable action, String code) {
        assertThatThrownBy(action::run).isInstanceOfSatisfying(ApiException.class,
                ex -> assertThat(ex.getCode()).isEqualTo(code));
    }
}
