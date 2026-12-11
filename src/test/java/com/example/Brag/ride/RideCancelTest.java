package com.example.Brag.ride;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.error.ErrorCodes;
import com.example.Brag.dispatch.CascadeDispatchService;
import com.example.Brag.dispatch.RideStatus;
import com.example.Brag.ride.dto.CancelRideRequest;
import com.example.Brag.ride.dto.RideResponse;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.DriverProfileRepository;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import com.example.Brag.user.VehicleType;
import java.math.BigDecimal;
import java.time.Instant;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.HttpStatus;

/** UC-13: hủy chuyến trước khi tài xế tới điểm đón, kèm các trạng thái bị cấm. */
@ExtendWith(MockitoExtension.class)
class RideCancelTest {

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
    void cancel_beforeArrive_ok() {
        Ride ride = ride(RideStatus.SEARCHING, user(2L, Role.PASSENGER), null);
        when(rideRepository.findByIdForUpdate(101L)).thenReturn(Optional.of(ride));

        RideResponse response = service.cancelRide(2L, 101L, new CancelRideRequest(CancelReason.CHANGED_MIND));

        assertThat(response.status()).isEqualTo(RideStatus.CANCELLED);
        assertThat(response.cancelReason()).isEqualTo("CHANGED_MIND");
        assertThat(response.cancelledAt()).isNotNull();
        verify(cascadeDispatchService).cancelDispatch(101L);
    }

    @Test
    void cancel_accepted_releasesDriver() {
        User driver = user(5L, Role.DRIVER);
        Ride ride = ride(RideStatus.ACCEPTED, user(2L, Role.PASSENGER), driver);
        DriverProfile profile = new DriverProfile(driver, "29A-111.11", VehicleType.CAR_4);
        profile.setUserId(5L);
        profile.setCurrentRideId(101L);

        when(rideRepository.findByIdForUpdate(101L)).thenReturn(Optional.of(ride));
        when(driverProfileRepository.findByIdForUpdate(5L)).thenReturn(Optional.of(profile));

        RideResponse response = service.cancelRide(2L, 101L, new CancelRideRequest(CancelReason.WAIT_TOO_LONG));

        assertThat(response.status()).isEqualTo(RideStatus.CANCELLED);
        assertThat(profile.getCurrentRideId()).isNull();
        assertThat(response.driver()).isNotNull();
        assertThat(response.driver().vehiclePlate()).isEqualTo("29A-111.11");
    }

    @Test
    void cancel_arrived_returns409WithDriverWaitedMessage() {
        Ride ride = ride(RideStatus.ARRIVED, user(2L, Role.PASSENGER), user(5L, Role.DRIVER));
        when(rideRepository.findByIdForUpdate(101L)).thenReturn(Optional.of(ride));

        assertThatThrownBy(() -> service.cancelRide(2L, 101L, new CancelRideRequest(CancelReason.CHANGED_MIND)))
                .isInstanceOfSatisfying(ApiException.class, ex -> {
                    assertThat(ex.getStatus()).isEqualTo(HttpStatus.CONFLICT);
                    assertThat(ex.getCode()).isEqualTo(ErrorCodes.INVALID_STATE_TRANSITION);
                    assertThat(ex.getMessage()).contains("tới điểm đón");
                });
    }

    @Test
    void cancel_completed_returns409() {
        Ride ride = ride(RideStatus.COMPLETED, user(2L, Role.PASSENGER), user(5L, Role.DRIVER));
        when(rideRepository.findByIdForUpdate(101L)).thenReturn(Optional.of(ride));

        assertThatThrownBy(() -> service.cancelRide(2L, 101L, new CancelRideRequest(CancelReason.CHANGED_MIND)))
                .isInstanceOfSatisfying(ApiException.class, ex -> {
                    assertThat(ex.getStatus()).isEqualTo(HttpStatus.CONFLICT);
                    assertThat(ex.getCode()).isEqualTo(ErrorCodes.INVALID_STATE_TRANSITION);
                });
    }

    @Test
    void cancel_notOwner_returns403() {
        Ride ride = ride(RideStatus.SEARCHING, user(2L, Role.PASSENGER), null);
        when(rideRepository.findByIdForUpdate(101L)).thenReturn(Optional.of(ride));

        assertThatThrownBy(() -> service.cancelRide(3L, 101L, new CancelRideRequest(CancelReason.OTHER)))
                .isInstanceOfSatisfying(ApiException.class, ex -> {
                    assertThat(ex.getStatus()).isEqualTo(HttpStatus.FORBIDDEN);
                    assertThat(ex.getCode()).isEqualTo(ErrorCodes.FORBIDDEN);
                });
    }

    @Test
    void cancel_unknownRide_returns404() {
        when(rideRepository.findByIdForUpdate(999L)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.cancelRide(2L, 999L, new CancelRideRequest(CancelReason.OTHER)))
                .isInstanceOfSatisfying(ApiException.class, ex -> {
                    assertThat(ex.getStatus()).isEqualTo(HttpStatus.NOT_FOUND);
                    assertThat(ex.getCode()).isEqualTo(ErrorCodes.NOT_FOUND);
                });
    }

    private static User user(Long id, Role role) {
        User user = new User("u" + id + "@brag.local", "hash", "Người dùng " + id, "090000000" + id, role);
        user.setId(id);
        return user;
    }

    private static Ride ride(RideStatus status, User passenger, User driver) {
        Ride ride = new Ride(passenger, 21.005, 105.843, "Cổng Parabol",
                21.0288, 105.8522, "Hồ Hoàn Kiếm",
                new BigDecimal("2.81"), new BigDecimal("1.0"), 38_000L);
        ride.setId(101L);
        ride.setStatus(status);
        ride.setDriver(driver);
        ride.setCreatedAt(Instant.parse("2026-11-03T02:15:00Z"));
        return ride;
    }
}
