package com.example.Brag.ride;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.Mockito.when;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.error.ErrorCodes;
import com.example.Brag.dispatch.CascadeDispatchService;
import com.example.Brag.dispatch.RideStatus;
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

/** UC-12: tài xế cập nhật trạng thái chuyến ARRIVED / IN_PROGRESS / COMPLETED. */
@ExtendWith(MockitoExtension.class)
class RideLifecycleTest {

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
    void arrive_setsArrivedAt() {
        Ride ride = ride(RideStatus.ACCEPTED, driver());
        when(rideRepository.findByIdForUpdate(101L)).thenReturn(Optional.of(ride));

        RideResponse response = service.driverArrive(5L, 101L);

        assertThat(response.status()).isEqualTo(RideStatus.ARRIVED);
        assertThat(ride.getArrivedAt()).isNotNull();
    }

    @Test
    void start_setsStartedAt() {
        Ride ride = ride(RideStatus.ARRIVED, driver());
        when(rideRepository.findByIdForUpdate(101L)).thenReturn(Optional.of(ride));

        RideResponse response = service.driverStart(5L, 101L);

        assertThat(response.status()).isEqualTo(RideStatus.IN_PROGRESS);
        assertThat(ride.getStartedAt()).isNotNull();
    }

    @Test
    void complete_setsCompletedAtAndReleasesDriver() {
        Ride ride = ride(RideStatus.IN_PROGRESS, driver());
        DriverProfile profile = profile();
        profile.setCurrentRideId(101L);
        when(rideRepository.findByIdForUpdate(101L)).thenReturn(Optional.of(ride));
        when(driverProfileRepository.findByIdForUpdate(5L)).thenReturn(Optional.of(profile));

        RideResponse response = service.driverComplete(5L, 101L);

        assertThat(response.status()).isEqualTo(RideStatus.COMPLETED);
        assertThat(ride.getCompletedAt()).isNotNull();
        assertThat(profile.getCurrentRideId()).isNull();
    }

    @Test
    void arrive_wrongDriver_returns403() {
        Ride ride = ride(RideStatus.ACCEPTED, driver());
        when(rideRepository.findByIdForUpdate(101L)).thenReturn(Optional.of(ride));

        assertApiError(() -> service.driverArrive(6L, 101L), HttpStatus.FORBIDDEN, ErrorCodes.FORBIDDEN);
    }

    @Test
    void arrive_rideWithoutDriver_returns403() {
        Ride ride = ride(RideStatus.SEARCHING, null);
        when(rideRepository.findByIdForUpdate(101L)).thenReturn(Optional.of(ride));

        assertApiError(() -> service.driverArrive(5L, 101L), HttpStatus.FORBIDDEN, ErrorCodes.FORBIDDEN);
    }

    @Test
    void start_invalidState_returns409() {
        Ride ride = ride(RideStatus.ACCEPTED, driver());
        when(rideRepository.findByIdForUpdate(101L)).thenReturn(Optional.of(ride));

        assertApiError(() -> service.driverStart(5L, 101L),
                HttpStatus.CONFLICT, ErrorCodes.INVALID_STATE_TRANSITION);
    }

    @Test
    void arrive_unknownRide_returns404() {
        when(rideRepository.findByIdForUpdate(999L)).thenReturn(Optional.empty());

        assertApiError(() -> service.driverArrive(5L, 999L), HttpStatus.NOT_FOUND, ErrorCodes.NOT_FOUND);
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

    private static Ride ride(RideStatus status, User driver) {
        Ride ride = new Ride(passenger(), 21.005, 105.843, "Cổng Parabol",
                21.0288, 105.8522, "Hồ Hoàn Kiếm",
                new BigDecimal("2.81"), new BigDecimal("1.0"), 38_000L);
        ride.setId(101L);
        ride.setStatus(status);
        ride.setDriver(driver);
        ride.setCreatedAt(Instant.parse("2026-11-03T02:15:00Z"));
        return ride;
    }

    private static DriverProfile profile() {
        DriverProfile profile = new DriverProfile(driver(), "29A-111.11", VehicleType.CAR_4);
        profile.setUserId(5L);
        return profile;
    }

    private static void assertApiError(Runnable call, HttpStatus status, String code) {
        assertThatThrownBy(call::run)
                .isInstanceOfSatisfying(ApiException.class, ex -> {
                    assertThat(ex.getStatus()).isEqualTo(status);
                    assertThat(ex.getCode()).isEqualTo(code);
                });
    }
}
