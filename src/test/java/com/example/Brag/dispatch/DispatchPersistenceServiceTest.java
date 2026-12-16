package com.example.Brag.dispatch;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.example.Brag.ride.Ride;
import com.example.Brag.ride.RideRepository;
import com.example.Brag.ride.RideStatusChangedEvent;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import java.math.BigDecimal;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.NullSource;
import org.junit.jupiter.params.provider.ValueSource;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.context.ApplicationEventPublisher;

@ExtendWith(MockitoExtension.class)
class DispatchPersistenceServiceTest {

    private static final Long RIDE_ID = 101L;
    private static final Long DRIVER_ID = 5L;
    private static final Instant NOW = Instant.parse("2026-11-18T10:00:00Z");

    @Mock private RideRepository rideRepository;
    @Mock private RideDispatchAttemptRepository attemptRepository;
    @Mock private ApplicationEventPublisher events;

    private DispatchPersistenceService service;

    @BeforeEach
    void setUp() {
        service = new DispatchPersistenceService(rideRepository, attemptRepository,
                Clock.fixed(NOW, ZoneOffset.UTC), events);
    }

    @Test
    void createOfferReturnsEmptyWhenRideDoesNotExist() {
        when(rideRepository.findByIdForUpdate(RIDE_ID)).thenReturn(Optional.empty());

        assertThat(service.createOffer(RIDE_ID, DRIVER_ID, 3, 1.2, 1.4,
                NOW, NOW.plusSeconds(15))).isEmpty();
        verify(attemptRepository, never()).save(any(RideDispatchAttempt.class));
    }

    @Test
    void createOfferMovesSearchingRideToDispatchingAndPersistsAttempt() {
        Ride ride = ride(RideStatus.SEARCHING);
        when(rideRepository.findByIdForUpdate(RIDE_ID)).thenReturn(Optional.of(ride));
        when(attemptRepository.save(any(RideDispatchAttempt.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));

        RideDispatchAttempt attempt = service.createOffer(RIDE_ID, DRIVER_ID, 5, 1.2, 1.4,
                NOW, NOW.plusSeconds(15)).orElseThrow();

        assertThat(ride.getStatus()).isEqualTo(RideStatus.DISPATCHING);
        assertThat(ride.getSearchRadiusKm()).isEqualTo((short) 5);
        assertThat(attempt.getRideId()).isEqualTo(RIDE_ID);
        assertThat(attempt.getDriverId()).isEqualTo(DRIVER_ID);
        assertThat(attempt.getExpiresAt()).isEqualTo(NOW.plusSeconds(15));
    }

    @ParameterizedTest
    @NullSource
    @ValueSource(shorts = 3)
    void createOfferKeepsRideDispatchingWhenInvitingAnotherDriver(Short previousRadiusKm) {
        Ride ride = ride(RideStatus.DISPATCHING);
        ride.setSearchRadiusKm(previousRadiusKm);
        when(rideRepository.findByIdForUpdate(RIDE_ID)).thenReturn(Optional.of(ride));
        when(attemptRepository.save(any(RideDispatchAttempt.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));

        assertThat(service.createOffer(RIDE_ID, DRIVER_ID, 7, 2.0, 2.1,
                NOW, NOW.plusSeconds(15))).isPresent();

        assertThat(ride.getStatus()).isEqualTo(RideStatus.DISPATCHING);
        assertThat(ride.getSearchRadiusKm()).isEqualTo((short) 7);
        verify(events).publishEvent(any(RideStatusChangedEvent.class));
    }

    @Test
    void createOfferReturnsEmptyWhenRideIsNoLongerDispatchable() {
        when(rideRepository.findByIdForUpdate(RIDE_ID))
                .thenReturn(Optional.of(ride(RideStatus.ACCEPTED)));

        assertThat(service.createOffer(RIDE_ID, DRIVER_ID, 3, 1.2, 1.4,
                NOW, NOW.plusSeconds(15))).isEmpty();
        verify(attemptRepository, never()).save(any(RideDispatchAttempt.class));
    }

    @Test
    void expireOfferReturnsFalseWhenRideDoesNotExist() {
        when(rideRepository.findByIdForUpdate(RIDE_ID)).thenReturn(Optional.empty());

        assertThat(service.expireOffer(RIDE_ID, DRIVER_ID, 900L)).isFalse();
        verify(attemptRepository, never()).findForUpdate(RIDE_ID, DRIVER_ID, DispatchAttemptResult.PENDING);
    }

    @Test
    void expireOfferReturnsFalseWhenRideIsNotDispatching() {
        when(rideRepository.findByIdForUpdate(RIDE_ID))
                .thenReturn(Optional.of(ride(RideStatus.CANCELLED)));

        assertThat(service.expireOffer(RIDE_ID, DRIVER_ID, 900L)).isFalse();
        verify(attemptRepository, never()).findForUpdate(RIDE_ID, DRIVER_ID, DispatchAttemptResult.PENDING);
    }

    @Test
    void expireOfferReturnsFalseWhenThereIsNoPendingAttempt() {
        when(rideRepository.findByIdForUpdate(RIDE_ID))
                .thenReturn(Optional.of(ride(RideStatus.DISPATCHING)));
        when(attemptRepository.findForUpdate(RIDE_ID, DRIVER_ID, DispatchAttemptResult.PENDING))
                .thenReturn(Optional.empty());

        assertThat(service.expireOffer(RIDE_ID, DRIVER_ID, 900L)).isFalse();
    }

    @Test
    void expireOfferReturnsFalseWhenAttemptIdDoesNotMatchScheduledTimeout() {
        when(rideRepository.findByIdForUpdate(RIDE_ID))
                .thenReturn(Optional.of(ride(RideStatus.DISPATCHING)));
        when(attemptRepository.findForUpdate(RIDE_ID, DRIVER_ID, DispatchAttemptResult.PENDING))
                .thenReturn(Optional.of(attempt(901L, NOW.minusSeconds(1))));

        assertThat(service.expireOffer(RIDE_ID, DRIVER_ID, 900L)).isFalse();
    }

    @Test
    void expireOfferReturnsFalseBeforeExpiry() {
        when(rideRepository.findByIdForUpdate(RIDE_ID))
                .thenReturn(Optional.of(ride(RideStatus.DISPATCHING)));
        when(attemptRepository.findForUpdate(RIDE_ID, DRIVER_ID, DispatchAttemptResult.PENDING))
                .thenReturn(Optional.of(attempt(900L, NOW.plusSeconds(1))));

        assertThat(service.expireOffer(RIDE_ID, DRIVER_ID, 900L)).isFalse();
    }

    @Test
    void expireOfferMarksAttemptTimedOutAtExpiryBoundary() {
        RideDispatchAttempt attempt = attempt(900L, NOW);
        when(rideRepository.findByIdForUpdate(RIDE_ID))
                .thenReturn(Optional.of(ride(RideStatus.DISPATCHING)));
        when(attemptRepository.findForUpdate(RIDE_ID, DRIVER_ID, DispatchAttemptResult.PENDING))
                .thenReturn(Optional.of(attempt));

        assertThat(service.expireOffer(RIDE_ID, DRIVER_ID, 900L)).isTrue();

        assertThat(attempt.getResult()).isEqualTo(DispatchAttemptResult.TIMEOUT);
        assertThat(attempt.getRespondedAt()).isEqualTo(NOW);
    }

    @Test
    void cancelRideWithoutDriversLeavesTerminalRideAndAttemptsUntouched() {
        when(rideRepository.findByIdForUpdate(RIDE_ID))
                .thenReturn(Optional.of(ride(RideStatus.COMPLETED)));

        service.cancelRideWithoutDrivers(RIDE_ID);

        verify(attemptRepository, never()).cancelPending(any(), any(), any());
        verify(events, never()).publishEvent(any(Object.class));
    }

    private static Ride ride(RideStatus status) {
        User passenger = new User("guest@example.com", "hash", "Khách", "0900000002", Role.PASSENGER);
        passenger.setId(2L);
        Ride ride = new Ride(passenger, 21, 105, "A", 21.01, 105, "B", BigDecimal.ONE, BigDecimal.ONE, 21000);
        ride.setId(RIDE_ID);
        ride.setStatus(status);
        return ride;
    }

    private static RideDispatchAttempt attempt(Long id, Instant expiresAt) {
        RideDispatchAttempt attempt = new RideDispatchAttempt(RIDE_ID, DRIVER_ID, 3,
                1.2, 1.4, NOW.minusSeconds(15), expiresAt);
        attempt.setId(id);
        return attempt;
    }
}
