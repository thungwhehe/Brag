package com.example.Brag.location;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.error.ErrorCodes;
import com.example.Brag.location.dto.DriverAvailabilityResponse;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.DriverProfileRepository;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.VehicleType;
import java.time.Instant;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.HttpStatus;

/** UC-08: bật/tắt Sẵn sàng, chặn tài xế chưa duyệt và tài xế đang có chuyến. */
@ExtendWith(MockitoExtension.class)
class DriverAvailabilityServiceTest {

    @Mock
    private DriverProfileRepository driverProfileRepository;

    private DriverAvailabilityService service;

    @BeforeEach
    void setUp() {
        service = new DriverAvailabilityService(driverProfileRepository);
    }

    @Test
    void approvedDriver_canGoOnline() {
        DriverProfile profile = profile(true, false);
        when(driverProfileRepository.findByIdForUpdate(5L)).thenReturn(Optional.of(profile));
        when(driverProfileRepository.saveAndFlush(any(DriverProfile.class))).thenAnswer(invocation -> {
            DriverProfile saved = invocation.getArgument(0);
            saved.setUpdatedAt(Instant.parse("2026-11-03T02:15:00Z"));
            return saved;
        });

        DriverAvailabilityResponse response = service.setAvailability(5L, true);

        assertThat(response.online()).isTrue();
        assertThat(response.updatedAt()).isEqualTo(Instant.parse("2026-11-03T02:15:00Z"));
        assertThat(profile.isOnline()).isTrue();
    }

    @Test
    void unapprovedDriver_cannotGoOnline() {
        DriverProfile profile = profile(false, false);
        when(driverProfileRepository.findByIdForUpdate(5L)).thenReturn(Optional.of(profile));

        assertApiError(() -> service.setAvailability(5L, true),
                HttpStatus.CONFLICT, ErrorCodes.DRIVER_NOT_APPROVED);
        verify(driverProfileRepository, never()).saveAndFlush(any());
    }

    @Test
    void driverWithActiveRide_cannotGoOffline() {
        DriverProfile profile = profile(true, true);
        when(driverProfileRepository.findByIdForUpdate(5L)).thenReturn(Optional.of(profile));
        when(driverProfileRepository.hasActiveRide(5L)).thenReturn(true);

        assertApiError(() -> service.setAvailability(5L, false),
                HttpStatus.CONFLICT, ErrorCodes.USER_HAS_ACTIVE_RIDE);
        verify(driverProfileRepository, never()).saveAndFlush(any());
    }

    @Test
    void approvedDriverWithoutActiveRide_canGoOffline() {
        DriverProfile profile = profile(true, true);
        when(driverProfileRepository.findByIdForUpdate(5L)).thenReturn(Optional.of(profile));
        when(driverProfileRepository.hasActiveRide(5L)).thenReturn(false);
        when(driverProfileRepository.saveAndFlush(any(DriverProfile.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));

        DriverAvailabilityResponse response = service.setAvailability(5L, false);

        assertThat(response.online()).isFalse();
        assertThat(profile.isOnline()).isFalse();
    }

    @Test
    void unknownDriver_returns404() {
        when(driverProfileRepository.findByIdForUpdate(999L)).thenReturn(Optional.empty());

        assertApiError(() -> service.setAvailability(999L, true),
                HttpStatus.NOT_FOUND, ErrorCodes.NOT_FOUND);
    }

    private static DriverProfile profile(boolean approved, boolean online) {
        User user = new User("taixe5@brag.local", "hash", "Tài xế 5", "0910000005", Role.DRIVER);
        user.setId(5L);
        DriverProfile profile = new DriverProfile(user, "29A-111.11", VehicleType.CAR_4);
        profile.setUserId(5L);
        profile.setApproved(approved);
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
