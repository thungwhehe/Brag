package com.example.Brag.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.error.ErrorCodes;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.DriverProfileRepository;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import com.example.Brag.user.VehicleType;
import com.example.Brag.user.dto.UserResponse;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.HttpStatus;

/** UC-04: khóa / mở khóa tài khoản. */
@ExtendWith(MockitoExtension.class)
class AdminUserServiceTest {

    private static final Long ADMIN_ID = 1L;

    @Mock
    private UserRepository userRepository;

    @Mock
    private DriverProfileRepository driverProfileRepository;

    private AdminUserService service;

    @BeforeEach
    void setUp() {
        service = new AdminUserService(userRepository, driverProfileRepository);
    }

    @Test
    void lockPassenger_setsInactive() {
        User passenger = user(2L, Role.PASSENGER, true);
        when(userRepository.findById(2L)).thenReturn(Optional.of(passenger));

        UserResponse response = service.updateStatus(ADMIN_ID, 2L, false);

        assertThat(response.active()).isFalse();
        assertThat(response.driverProfile()).isNull();
        assertThat(passenger.isActive()).isFalse();
        verify(driverProfileRepository, never()).hasActiveRide(anyLong());
    }

    @Test
    void unlockPassenger_setsActive() {
        User passenger = user(2L, Role.PASSENGER, false);
        when(userRepository.findById(2L)).thenReturn(Optional.of(passenger));

        UserResponse response = service.updateStatus(ADMIN_ID, 2L, true);

        assertThat(response.active()).isTrue();
        assertThat(passenger.isActive()).isTrue();
    }

    @Test
    void lockDriverWithoutRide_setsInactiveAndOffline() {
        DriverProfile profile = driver(5L, true);
        when(userRepository.findById(5L)).thenReturn(Optional.of(profile.getUser()));
        when(driverProfileRepository.findByIdForUpdate(5L)).thenReturn(Optional.of(profile));
        when(driverProfileRepository.hasActiveRide(5L)).thenReturn(false);

        UserResponse response = service.updateStatus(ADMIN_ID, 5L, false);

        assertThat(response.active()).isFalse();
        assertThat(response.driverProfile()).isNotNull();
        assertThat(response.driverProfile().online()).isFalse();
        assertThat(profile.isOnline()).isFalse();
    }

    @Test
    void lockDriverWithActiveRide_returns409AndKeepsActive() {
        DriverProfile profile = driver(5L, true);
        when(userRepository.findById(5L)).thenReturn(Optional.of(profile.getUser()));
        when(driverProfileRepository.findByIdForUpdate(5L)).thenReturn(Optional.of(profile));
        when(driverProfileRepository.hasActiveRide(5L)).thenReturn(true);

        assertApiError(() -> service.updateStatus(ADMIN_ID, 5L, false),
                HttpStatus.CONFLICT, ErrorCodes.USER_HAS_ACTIVE_RIDE);
        assertThat(profile.getUser().isActive()).isTrue();
        assertThat(profile.isOnline()).isTrue();
    }

    @Test
    void unlockDriver_doesNotCheckRideOrChangeOnline() {
        DriverProfile profile = driver(5L, false);
        profile.getUser().setActive(false);
        when(userRepository.findById(5L)).thenReturn(Optional.of(profile.getUser()));
        when(driverProfileRepository.findByIdForUpdate(5L)).thenReturn(Optional.of(profile));

        UserResponse response = service.updateStatus(ADMIN_ID, 5L, true);

        assertThat(response.active()).isTrue();
        verify(driverProfileRepository, never()).hasActiveRide(anyLong());
    }

    @Test
    void adminLocksSelf_returns403() {
        User admin = user(ADMIN_ID, Role.ADMIN, true);
        when(userRepository.findById(ADMIN_ID)).thenReturn(Optional.of(admin));

        assertApiError(() -> service.updateStatus(ADMIN_ID, ADMIN_ID, false), HttpStatus.FORBIDDEN, ErrorCodes.FORBIDDEN);
        assertThat(admin.isActive()).isTrue();
    }

    @Test
    void adminUnlocksSelf_isNoOpSuccess() {
        User admin = user(ADMIN_ID, Role.ADMIN, true);
        when(userRepository.findById(ADMIN_ID)).thenReturn(Optional.of(admin));

        assertThat(service.updateStatus(ADMIN_ID, ADMIN_ID, true).active()).isTrue();
    }

    @Test
    void unknownUser_returns404() {
        when(userRepository.findById(999L)).thenReturn(Optional.empty());

        assertApiError(() -> service.updateStatus(ADMIN_ID, 999L, false), HttpStatus.NOT_FOUND, ErrorCodes.NOT_FOUND);
    }

    private static User user(Long id, Role role, boolean active) {
        User user = new User("u" + id + "@brag.local", "hash", "Người dùng " + id, "0900000000", role);
        user.setId(id);
        user.setActive(active);
        return user;
    }

    private static DriverProfile driver(Long id, boolean online) {
        DriverProfile profile = new DriverProfile(user(id, Role.DRIVER, true), "30G-777.77", VehicleType.CAR_4);
        profile.setUserId(id);
        profile.setApproved(true);
        profile.setOnline(online);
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
