package com.example.Brag.ride;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.Mockito.when;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.error.ErrorCodes;
import com.example.Brag.dispatch.CascadeDispatchService;
import com.example.Brag.dispatch.RideStatus;
import com.example.Brag.ride.dto.DriverLocationResponse;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.DriverProfileRepository;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import com.example.Brag.user.VehicleType;
import java.math.BigDecimal;
import java.time.Duration;
import java.time.Instant;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.HttpStatus;

/** FR-06: hành khách đọc vị trí tài xế, stale khi vị trí cũ hơn 30 giây. */
@ExtendWith(MockitoExtension.class)
class DriverLocationTest {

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
    void acceptedRide_withFreshLocation_isNotStale() {
        Ride ride = ride(RideStatus.ACCEPTED);
        givenRide(ride);
        givenProfile(freshProfile());

        DriverLocationResponse response = service.getDriverLocation(2L, Role.PASSENGER, 101L);

        assertThat(response.rideId()).isEqualTo(101L);
        assertThat(response.driverId()).isEqualTo(5L);
        assertThat(response.lat()).isEqualTo(21.006);
        assertThat(response.lng()).isEqualTo(105.844);
        assertThat(response.stale()).isFalse();
    }

    @Test
    void oldLocation_isStale() {
        Ride ride = ride(RideStatus.IN_PROGRESS);
        givenRide(ride);
        DriverProfile profile = freshProfile();
        profile.setLocationUpdatedAt(Instant.now().minus(Duration.ofSeconds(31)));
        givenProfile(profile);

        assertThat(service.getDriverLocation(2L, Role.PASSENGER, 101L).stale()).isTrue();
    }

    @Test
    void missingLocation_isStale() {
        Ride ride = ride(RideStatus.ARRIVED);
        givenRide(ride);
        DriverProfile profile = profile();
        profile.setLat(null);
        profile.setLng(null);
        profile.setLocationUpdatedAt(null);
        when(driverProfileRepository.findById(5L)).thenReturn(Optional.of(profile));

        DriverLocationResponse response = service.getDriverLocation(2L, Role.PASSENGER, 101L);

        assertThat(response.lat()).isNull();
        assertThat(response.updatedAt()).isNull();
        assertThat(response.stale()).isTrue();
    }

    @Test
    void rideWithoutDriver_returns409() {
        Ride ride = ride(RideStatus.DISPATCHING);
        ride.setDriver(null);
        givenRide(ride);

        assertApiError(() -> service.getDriverLocation(2L, Role.PASSENGER, 101L),
                HttpStatus.CONFLICT, ErrorCodes.INVALID_STATE_TRANSITION, "chưa có tài xế");
    }

    @Test
    void completedRide_returns409() {
        Ride ride = ride(RideStatus.COMPLETED);
        givenRide(ride);

        assertApiError(() -> service.getDriverLocation(2L, Role.PASSENGER, 101L),
                HttpStatus.CONFLICT, ErrorCodes.INVALID_STATE_TRANSITION, "đã kết thúc");
    }

    @Test
    void otherPassenger_returns403() {
        givenRide(ride(RideStatus.ACCEPTED));

        assertApiError(() -> service.getDriverLocation(3L, Role.PASSENGER, 101L),
                HttpStatus.FORBIDDEN, ErrorCodes.FORBIDDEN, null);
    }

    @Test
    void admin_canViewLocation() {
        givenRide(ride(RideStatus.ACCEPTED));
        givenProfile(freshProfile());

        assertThat(service.getDriverLocation(1L, Role.ADMIN, 101L).driverId()).isEqualTo(5L);
    }

    private void givenRide(Ride ride) {
        when(rideRepository.findById(101L)).thenReturn(Optional.of(ride));
    }

    private void givenProfile(DriverProfile profile) {
        when(driverProfileRepository.findById(5L)).thenReturn(Optional.of(profile));
    }

    private static User passenger() {
        User user = new User("khach@brag.local", "hash", "Khách", "0900000002", Role.PASSENGER);
        user.setId(2L);
        return user;
    }

    private static User driver() {
        User user = new User("taixe@brag.local", "hash", "Tài xế", "0910000005", Role.DRIVER);
        user.setId(5L);
        return user;
    }

    private static Ride ride(RideStatus status) {
        Ride ride = new Ride(passenger(), 21.005, 105.843, "Cổng Parabol",
                21.0288, 105.8522, "Hồ Hoàn Kiếm",
                new BigDecimal("2.81"), new BigDecimal("1.0"), 38_000L);
        ride.setId(101L);
        ride.setStatus(status);
        ride.setDriver(driver());
        ride.setCreatedAt(Instant.parse("2026-11-03T02:15:00Z"));
        return ride;
    }

    private static DriverProfile profile() {
        DriverProfile profile = new DriverProfile(driver(), "29A-111.11", VehicleType.CAR_4);
        profile.setUserId(5L);
        return profile;
    }

    private static DriverProfile freshProfile() {
        DriverProfile profile = profile();
        profile.setLat(21.006);
        profile.setLng(105.844);
        profile.setLocationUpdatedAt(Instant.now());
        return profile;
    }

    private static void assertApiError(Runnable call, HttpStatus status, String code, String messagePart) {
        assertThatThrownBy(call::run)
                .isInstanceOfSatisfying(ApiException.class, ex -> {
                    assertThat(ex.getStatus()).isEqualTo(status);
                    assertThat(ex.getCode()).isEqualTo(code);
                    if (messagePart != null) {
                        assertThat(ex.getMessage()).contains(messagePart);
                    }
                });
    }
}
