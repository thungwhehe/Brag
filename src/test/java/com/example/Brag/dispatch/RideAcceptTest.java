package com.example.Brag.dispatch;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.error.ErrorCodes;
import com.example.Brag.ride.Ride;
import com.example.Brag.ride.RideRepository;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.DriverProfileRepository;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.VehicleType;
import java.math.BigDecimal;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.HttpStatus;

/** FR-11/NFR-02 unit coverage for accepting and rejecting dispatch offers. */
@ExtendWith(MockitoExtension.class)
class RideAcceptTest {

    private static final Instant NOW = Instant.parse("2026-11-10T10:00:00Z");

    @Mock private RideRepository rideRepository;
    @Mock private DriverProfileRepository driverProfileRepository;
    @Mock private CascadeDispatchService cascadeDispatchService;
    @Mock private DispatchOfferQueryRepository offerQueryRepository;
    @Mock private RideDispatchAttemptRepository attemptRepository;

    private DispatchService service;

    @BeforeEach
    void setUp() {
        service = new DispatchService(rideRepository, attemptRepository, driverProfileRepository,
                cascadeDispatchService, offerQueryRepository, Clock.fixed(NOW, ZoneOffset.UTC), event -> { });
    }

    @Test
    void acceptsCurrentUnexpiredOfferAndReservesDriver() {
        Ride ride = ride(RideStatus.DISPATCHING);
        RideDispatchAttempt attempt = attempt(NOW.plusSeconds(15));
        DriverProfile profile = profile(true, null, true);
        when(rideRepository.findByIdForUpdate(101L)).thenReturn(Optional.of(ride));
        when(attemptRepository.findForUpdate(101L, 5L, DispatchAttemptResult.PENDING))
                .thenReturn(Optional.of(attempt));
        when(driverProfileRepository.findByIdForUpdate(5L)).thenReturn(Optional.of(profile));
        when(driverProfileRepository.hasActiveRide(5L)).thenReturn(false);

        var response = service.acceptRide(5L, 101L);

        assertThat(response.status()).isEqualTo(RideStatus.ACCEPTED);
        assertThat(response.driver().id()).isEqualTo(5L);
        assertThat(ride.getAcceptedAt()).isEqualTo(NOW);
        assertThat(profile.getCurrentRideId()).isEqualTo(101L);
        assertThat(attempt.getResult()).isEqualTo(DispatchAttemptResult.ACCEPTED);
        assertThat(attempt.getRespondedAt()).isEqualTo(NOW);
        verify(cascadeDispatchService).handleDriverAcceptance(101L, 5L);
    }

    @Test
    void missingRide_returns404() {
        when(rideRepository.findByIdForUpdate(101L)).thenReturn(Optional.empty());

        assertApiError(() -> service.acceptRide(5L, 101L), HttpStatus.NOT_FOUND, ErrorCodes.NOT_FOUND);
    }

    @Test
    void rideNoLongerDispatching_returns409() {
        when(rideRepository.findByIdForUpdate(101L)).thenReturn(Optional.of(ride(RideStatus.ACCEPTED)));

        assertOfferNotActive(() -> service.acceptRide(5L, 101L));
    }

    @Test
    void driverWithoutPendingOffer_returns409() {
        when(rideRepository.findByIdForUpdate(101L)).thenReturn(Optional.of(ride(RideStatus.DISPATCHING)));
        when(attemptRepository.findForUpdate(101L, 5L, DispatchAttemptResult.PENDING))
                .thenReturn(Optional.empty());

        assertOfferNotActive(() -> service.acceptRide(5L, 101L));
    }

    @Test
    void expiredOffer_returns409() {
        when(rideRepository.findByIdForUpdate(101L)).thenReturn(Optional.of(ride(RideStatus.DISPATCHING)));
        when(attemptRepository.findForUpdate(101L, 5L, DispatchAttemptResult.PENDING))
                .thenReturn(Optional.of(attempt(NOW)));

        assertOfferNotActive(() -> service.acceptRide(5L, 101L));
    }

    @Test
    void missingDriverProfile_returns403() {
        when(rideRepository.findByIdForUpdate(101L)).thenReturn(Optional.of(ride(RideStatus.DISPATCHING)));
        when(attemptRepository.findForUpdate(101L, 5L, DispatchAttemptResult.PENDING))
                .thenReturn(Optional.of(attempt(NOW.plusSeconds(15))));
        when(driverProfileRepository.findByIdForUpdate(5L)).thenReturn(Optional.empty());

        assertApiError(() -> service.acceptRide(5L, 101L), HttpStatus.FORBIDDEN, ErrorCodes.FORBIDDEN);
    }

    @Test
    void unapprovedDriver_returns403() {
        when(rideRepository.findByIdForUpdate(101L)).thenReturn(Optional.of(ride(RideStatus.DISPATCHING)));
        when(attemptRepository.findForUpdate(101L, 5L, DispatchAttemptResult.PENDING))
                .thenReturn(Optional.of(attempt(NOW.plusSeconds(15))));
        when(driverProfileRepository.findByIdForUpdate(5L)).thenReturn(Optional.of(profile(false, null, true)));

        assertApiError(() -> service.acceptRide(5L, 101L), HttpStatus.FORBIDDEN, ErrorCodes.FORBIDDEN);
    }

    @Test
    void inactiveDriver_returns403() {
        when(rideRepository.findByIdForUpdate(101L)).thenReturn(Optional.of(ride(RideStatus.DISPATCHING)));
        when(attemptRepository.findForUpdate(101L, 5L, DispatchAttemptResult.PENDING))
                .thenReturn(Optional.of(attempt(NOW.plusSeconds(15))));
        when(driverProfileRepository.findByIdForUpdate(5L)).thenReturn(Optional.of(profile(true, null, false)));

        assertApiError(() -> service.acceptRide(5L, 101L), HttpStatus.FORBIDDEN, ErrorCodes.FORBIDDEN);
    }

    @Test
    void driverAlreadyHasRide_returns409() {
        when(rideRepository.findByIdForUpdate(101L)).thenReturn(Optional.of(ride(RideStatus.DISPATCHING)));
        when(attemptRepository.findForUpdate(101L, 5L, DispatchAttemptResult.PENDING))
                .thenReturn(Optional.of(attempt(NOW.plusSeconds(15))));
        when(driverProfileRepository.findByIdForUpdate(5L)).thenReturn(Optional.of(profile(true, 77L, true)));

        assertApiError(() -> service.acceptRide(5L, 101L), HttpStatus.CONFLICT, ErrorCodes.USER_HAS_ACTIVE_RIDE);
    }

    @Test
    void activeRideExistsEvenWhenProfilePointerIsEmpty_returns409() {
        when(rideRepository.findByIdForUpdate(101L)).thenReturn(Optional.of(ride(RideStatus.DISPATCHING)));
        when(attemptRepository.findForUpdate(101L, 5L, DispatchAttemptResult.PENDING))
                .thenReturn(Optional.of(attempt(NOW.plusSeconds(15))));
        when(driverProfileRepository.findByIdForUpdate(5L)).thenReturn(Optional.of(profile(true, null, true)));
        when(driverProfileRepository.hasActiveRide(5L)).thenReturn(true);

        assertApiError(() -> service.acceptRide(5L, 101L), HttpStatus.CONFLICT, ErrorCodes.USER_HAS_ACTIVE_RIDE);
    }

    @Test
    void rejectMarksAttemptAndAdvancesCascade() {
        RideDispatchAttempt attempt = attempt(NOW.plusSeconds(15));
        when(rideRepository.findByIdForUpdate(101L)).thenReturn(Optional.of(ride(RideStatus.DISPATCHING)));
        when(attemptRepository.findForUpdate(101L, 5L, DispatchAttemptResult.PENDING))
                .thenReturn(Optional.of(attempt));

        service.rejectRide(5L, 101L);

        assertThat(attempt.getResult()).isEqualTo(DispatchAttemptResult.REJECTED);
        assertThat(attempt.getRespondedAt()).isEqualTo(NOW);
        verify(cascadeDispatchService).handleDriverRejectionOrTimeout(101L, 5L);
    }

    private static Ride ride(RideStatus status) {
        User passenger = user(2L, Role.PASSENGER, true);
        Ride ride = new Ride(passenger, 21.005, 105.843, "Pickup",
                21.0288, 105.8522, "Dropoff", new BigDecimal("2.81"),
                new BigDecimal("1.0"), 38_000L);
        ride.setId(101L);
        ride.setStatus(status);
        return ride;
    }

    private static RideDispatchAttempt attempt(Instant expiresAt) {
        return new RideDispatchAttempt(101L, 5L, 3, 0.1, 0.1, NOW.minusSeconds(15), expiresAt);
    }

    private static DriverProfile profile(boolean approved, Long currentRideId, boolean active) {
        User driver = user(5L, Role.DRIVER, active);
        DriverProfile profile = new DriverProfile(driver, "29A-111.11", VehicleType.CAR_4);
        profile.setUserId(5L);
        profile.setApproved(approved);
        profile.setCurrentRideId(currentRideId);
        return profile;
    }

    private static User user(Long id, Role role, boolean active) {
        User user = new User("u" + id + "@brag.local", "hash", "User " + id, "0900000000", role);
        user.setId(id);
        user.setActive(active);
        return user;
    }

    private static void assertOfferNotActive(Runnable call) {
        assertApiError(call, HttpStatus.CONFLICT, ErrorCodes.OFFER_NOT_ACTIVE);
    }

    private static void assertApiError(Runnable call, HttpStatus status, String code) {
        assertThatThrownBy(call::run)
                .isInstanceOfSatisfying(ApiException.class, exception -> {
                    assertThat(exception.getStatus()).isEqualTo(status);
                    assertThat(exception.getCode()).isEqualTo(code);
                });
    }
}
