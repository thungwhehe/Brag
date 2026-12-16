package com.example.Brag.ride;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyDouble;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.error.ErrorCodes;
import com.example.Brag.common.web.PageResponse;
import com.example.Brag.dispatch.CascadeDispatchService;
import com.example.Brag.dispatch.RideStatus;
import com.example.Brag.ride.dto.CreateRideRequest;
import com.example.Brag.ride.dto.EstimateRideRequest;
import com.example.Brag.ride.dto.GeoPointRequest;
import com.example.Brag.ride.dto.RideResponse;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.DriverProfileRepository;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import com.example.Brag.user.VehicleType;
import java.math.BigDecimal;
import java.sql.SQLException;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;
import org.springframework.http.HttpStatus;

@ExtendWith(MockitoExtension.class)
class RideServiceTest {

    @Mock
    private RideRepository rideRepository;

    @Mock
    private UserRepository userRepository;

    @Mock
    private DriverProfileRepository driverProfileRepository;

    @Mock
    private CascadeDispatchService cascadeDispatchService;

    private RideService service;

    @BeforeEach
    void setUp() {
        service = new RideService(rideRepository, userRepository, driverProfileRepository,
                new FareCalculator(new PricingProperties()), cascadeDispatchService, event -> { });
    }

    @Test
    void estimate_matchesPostmanContract() {
        EstimateRideRequest request = new EstimateRideRequest(
                point(21.005, 105.843), point(21.0288, 105.8522), VehicleType.CAR_4);

        FareCalculator.FareEstimate estimate = service.estimate(request);

        assertThat(estimate.distanceKm()).isEqualTo(2.81);
        assertThat(estimate.baseFare()).isEqualTo(12_000L);
        assertThat(estimate.perKmRate()).isEqualTo(9_000L);
        assertThat(estimate.surgeMultiplier()).isEqualTo(1.0);
        assertThat(estimate.estimatedFare()).isEqualTo(38_000L);
        assertThat(estimate.currency()).isEqualTo("VND");
    }

    @Test
    void estimate_highDemand_appliesSurge() {
        when(rideRepository.countByStatusIn(any())).thenReturn(16L);
        when(driverProfileRepository.countAvailableDrivers()).thenReturn(10L);

        FareCalculator.FareEstimate estimate = service.estimate(estimateRequest());

        assertThat(estimate.surgeMultiplier()).isEqualTo(1.3);
        assertThat(estimate.estimatedFare()).isEqualTo(49_000L);
    }

    @Test
    void estimate_rEleven_applies1Point1Surge() {
        when(rideRepository.countByStatusIn(any())).thenReturn(11L);
        when(driverProfileRepository.countAvailableDrivers()).thenReturn(10L);

        FareCalculator.FareEstimate estimate = service.estimate(estimateRequest());

        assertThat(estimate.surgeMultiplier()).isEqualTo(1.1);
        assertThat(estimate.estimatedFare()).isEqualTo(42_000L);
    }

    @Test
    void estimate_noSupply_appliesMaxSurge() {
        when(rideRepository.countByStatusIn(any())).thenReturn(5L);
        when(driverProfileRepository.countAvailableDrivers()).thenReturn(0L);

        FareCalculator.FareEstimate estimate = service.estimate(estimateRequest());

        assertThat(estimate.surgeMultiplier()).isEqualTo(2.0);
        assertThat(estimate.estimatedFare()).isEqualTo(75_000L);
    }

    @Test
    void estimate_demandNotAboveSupply_usesBaseSurge() {
        when(rideRepository.countByStatusIn(any())).thenReturn(5L);
        when(driverProfileRepository.countAvailableDrivers()).thenReturn(10L);

        FareCalculator.FareEstimate estimate = service.estimate(estimateRequest());

        assertThat(estimate.surgeMultiplier()).isEqualTo(1.0);
        assertThat(estimate.estimatedFare()).isEqualTo(38_000L);
    }

    @Test
    void createRide_locksSurgeAtCreation() {
        when(rideRepository.existsByPassengerIdAndStatusIn(eq(2L), any())).thenReturn(false);
        when(userRepository.findById(2L)).thenReturn(Optional.of(user(2L, Role.PASSENGER)));
        when(rideRepository.countByStatusIn(any())).thenReturn(16L);
        when(driverProfileRepository.countAvailableDrivers()).thenReturn(10L);
        when(rideRepository.saveAndFlush(any(Ride.class))).thenAnswer(invocation -> {
            Ride ride = invocation.getArgument(0);
            ride.setId(101L);
            ride.setCreatedAt(Instant.parse("2026-11-03T02:15:00Z"));
            return ride;
        });

        RideResponse response = service.createRide(2L, createRequest());

        ArgumentCaptor<Ride> saved = ArgumentCaptor.forClass(Ride.class);
        verify(rideRepository).saveAndFlush(saved.capture());
        assertThat(saved.getValue().getSurgeMultiplier()).isEqualByComparingTo("1.3");
        assertThat(saved.getValue().getFare()).isEqualTo(49_000L);
        assertThat(response.surgeMultiplier()).isEqualByComparingTo("1.3");
        assertThat(response.fare()).isEqualTo(49_000L);
    }

    @Test
    void createRide_surgeRoseSinceQuote_throwsFareChanged() {
        when(rideRepository.existsByPassengerIdAndStatusIn(eq(2L), any())).thenReturn(false);
        when(userRepository.findById(2L)).thenReturn(Optional.of(user(2L, Role.PASSENGER)));
        when(rideRepository.countByStatusIn(any())).thenReturn(16L);
        when(driverProfileRepository.countAvailableDrivers()).thenReturn(10L);

        // Quoted 38.000đ without surge, surge is 1.3 (49.000đ) when booking.
        assertApiError(() -> service.createRide(2L, createRequest(38_000L)),
                HttpStatus.CONFLICT, "FARE_CHANGED");
        verify(rideRepository, never()).saveAndFlush(any());
    }

    @Test
    void createRide_surgeFellSinceQuote_chargesLowerFare() {
        when(rideRepository.existsByPassengerIdAndStatusIn(eq(2L), any())).thenReturn(false);
        when(userRepository.findById(2L)).thenReturn(Optional.of(user(2L, Role.PASSENGER)));
        when(rideRepository.saveAndFlush(any(Ride.class))).thenAnswer(invocation -> {
            Ride ride = invocation.getArgument(0);
            ride.setId(101L);
            ride.setCreatedAt(Instant.parse("2026-11-03T02:15:00Z"));
            return ride;
        });

        // Quoted 49.000đ under surge, no surge (38.000đ) when booking.
        RideResponse response = service.createRide(2L, createRequest(49_000L));

        assertThat(response.fare()).isEqualTo(38_000L);
    }

    @Test
    void createRide_ok_persistsSearchingAndStartsDispatch() {
        when(rideRepository.existsByPassengerIdAndStatusIn(eq(2L), any())).thenReturn(false);
        when(userRepository.findById(2L)).thenReturn(Optional.of(user(2L, Role.PASSENGER)));
        when(rideRepository.saveAndFlush(any(Ride.class))).thenAnswer(invocation -> {
            Ride ride = invocation.getArgument(0);
            ride.setId(101L);
            ride.setCreatedAt(Instant.parse("2026-11-03T02:15:00Z"));
            return ride;
        });

        RideResponse response = service.createRide(2L, createRequest());

        assertThat(response.id()).isEqualTo(101L);
        assertThat(response.status()).isEqualTo(RideStatus.SEARCHING);
        assertThat(response.distanceKm()).isEqualByComparingTo("2.81");
        assertThat(response.surgeMultiplier()).isEqualByComparingTo("1.0");
        assertThat(response.fare()).isEqualTo(38_000L);
        assertThat(response.searchRadiusKm()).isEqualTo(3);
        assertThat(response.driver()).isNull();
        verify(cascadeDispatchService).startDispatch(101L, 21.005, 105.843, VehicleType.CAR_4);
    }

    @Test
    void createRide_activeExists_throws409() {
        when(rideRepository.existsByPassengerIdAndStatusIn(eq(2L), any())).thenReturn(true);

        assertApiError(() -> service.createRide(2L, createRequest()),
                HttpStatus.CONFLICT, ErrorCodes.ACTIVE_RIDE_EXISTS);
        verify(rideRepository, never()).saveAndFlush(any());
        verify(cascadeDispatchService, never()).startDispatch(any(), anyDouble(), anyDouble(), any());
    }

    @Test
    void createRide_concurrentDuplicate_caughtByUniqueIndex() {
        when(rideRepository.existsByPassengerIdAndStatusIn(eq(2L), any())).thenReturn(false);
        when(userRepository.findById(2L)).thenReturn(Optional.of(user(2L, Role.PASSENGER)));
        when(rideRepository.saveAndFlush(any(Ride.class))).thenThrow(
                new DataIntegrityViolationException("could not execute statement", new SQLException(
                        "duplicate key value violates unique constraint \"ux_rides_active_passenger\"")));

        assertApiError(() -> service.createRide(2L, createRequest()),
                HttpStatus.CONFLICT, ErrorCodes.ACTIVE_RIDE_EXISTS);
    }

    @Test
    void createRide_unknownPassenger_returns404() {
        when(rideRepository.existsByPassengerIdAndStatusIn(eq(2L), any())).thenReturn(false);
        when(userRepository.findById(2L)).thenReturn(Optional.empty());

        assertApiError(() -> service.createRide(2L, createRequest()),
                HttpStatus.NOT_FOUND, ErrorCodes.NOT_FOUND);
    }

    @Test
    void getRide_owner_ok() {
        Ride ride = ride(101L, RideStatus.DISPATCHING, user(2L, Role.PASSENGER), null);
        when(rideRepository.findById(101L)).thenReturn(Optional.of(ride));

        RideResponse response = service.getRide(2L, Role.PASSENGER, 101L);

        assertThat(response.id()).isEqualTo(101L);
        assertThat(response.status()).isEqualTo(RideStatus.DISPATCHING);
        assertThat(response.passenger().fullName()).isEqualTo("Người dùng 2");
    }

    @Test
    void getRide_admin_canViewAnyRide() {
        Ride ride = ride(101L, RideStatus.ACCEPTED, user(2L, Role.PASSENGER), user(5L, Role.DRIVER));
        when(rideRepository.findById(101L)).thenReturn(Optional.of(ride));

        RideResponse response = service.getRide(1L, Role.ADMIN, 101L);

        assertThat(response.id()).isEqualTo(101L);
    }

    @Test
    void getRide_otherUser_returns403() {
        Ride ride = ride(101L, RideStatus.DISPATCHING, user(2L, Role.PASSENGER), null);
        when(rideRepository.findById(101L)).thenReturn(Optional.of(ride));

        assertApiError(() -> service.getRide(3L, Role.PASSENGER, 101L),
                HttpStatus.FORBIDDEN, ErrorCodes.FORBIDDEN);
    }

    @Test
    void getRide_unknown_returns404() {
        when(rideRepository.findById(999L)).thenReturn(Optional.empty());

        assertApiError(() -> service.getRide(2L, Role.PASSENGER, 999L),
                HttpStatus.NOT_FOUND, ErrorCodes.NOT_FOUND);
    }

    @Test
    void getHistory_returnsPassengerPageWithDriver() {
        Ride ride = ride(101L, RideStatus.COMPLETED, user(2L, Role.PASSENGER), user(5L, Role.DRIVER));
        when(rideRepository.findByPassengerId(eq(2L), any())).thenReturn(
                new PageImpl<>(List.of(ride), PageRequest.of(0, 10), 1));

        DriverProfile profile = new DriverProfile(ride.getDriver(), "29A-111.11", VehicleType.CAR_4);
        profile.setUserId(5L);
        when(driverProfileRepository.findAllById(any())).thenReturn(List.of(profile));

        PageResponse<RideResponse> response = service.getHistory(2L, 0, 10);

        assertThat(response.totalElements()).isEqualTo(1);
        assertThat(response.page()).isZero();
        assertThat(response.size()).isEqualTo(10);
        assertThat(response.content()).singleElement().satisfies(item -> {
            assertThat(item.id()).isEqualTo(101L);
            assertThat(item.driver()).isNotNull();
            assertThat(item.driver().vehiclePlate()).isEqualTo("29A-111.11");
        });
    }

    @Test
    void currentRide_returnsMostRecentActiveRide() {
        Ride ride = ride(101L, RideStatus.ACCEPTED, user(2L, Role.PASSENGER), null);
        when(rideRepository.findFirstByPassengerIdAndStatusInOrderByCreatedAtDesc(eq(2L), any()))
                .thenReturn(Optional.of(ride));

        assertThat(service.currentRide(2L)).hasValueSatisfying(
                response -> assertThat(response.id()).isEqualTo(101L));
    }

    @Test
    void currentRide_none_returnsEmpty() {
        when(rideRepository.findFirstByPassengerIdAndStatusInOrderByCreatedAtDesc(eq(2L), any()))
                .thenReturn(Optional.empty());

        assertThat(service.currentRide(2L)).isEmpty();
    }

    private static CreateRideRequest createRequest() {
        return new CreateRideRequest(
                new GeoPointRequest(21.005, 105.843, "Cổng Parabol, Đại học Bách khoa Hà Nội"),
                new GeoPointRequest(21.0288, 105.8522, "Hồ Hoàn Kiếm"),
                VehicleType.CAR_4);
    }

    private static CreateRideRequest createRequest(long expectedFare) {
        return new CreateRideRequest(
                new GeoPointRequest(21.005, 105.843, "Cổng Parabol, Đại học Bách khoa Hà Nội"),
                new GeoPointRequest(21.0288, 105.8522, "Hồ Hoàn Kiếm"),
                VehicleType.CAR_4, null, expectedFare);
    }

    private static EstimateRideRequest estimateRequest() {
        return new EstimateRideRequest(point(21.005, 105.843), point(21.0288, 105.8522), VehicleType.CAR_4);
    }

    private static GeoPointRequest point(double lat, double lng) {
        return new GeoPointRequest(lat, lng, null);
    }

    private static User user(Long id, Role role) {
        User user = new User("u" + id + "@brag.local", "hash", "Người dùng " + id, "090000000" + id, role);
        user.setId(id);
        return user;
    }

    private static Ride ride(Long id, RideStatus status, User passenger, User driver) {
        Ride ride = new Ride(passenger, 21.005, 105.843, "Cổng Parabol",
                21.0288, 105.8522, "Hồ Hoàn Kiếm",
                new BigDecimal("2.81"), new BigDecimal("1.0"), 38_000L);
        ride.setId(id);
        ride.setStatus(status);
        ride.setDriver(driver);
        ride.setCreatedAt(Instant.parse("2026-11-03T02:15:00Z"));
        return ride;
    }

    private static void assertApiError(Runnable call, HttpStatus status, String code) {
        assertThatThrownBy(call::run)
                .isInstanceOfSatisfying(ApiException.class, ex -> {
                    assertThat(ex.getStatus()).isEqualTo(status);
                    assertThat(ex.getCode()).isEqualTo(code);
                });
    }
}
