package com.example.Brag.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.example.Brag.admin.dto.CreateDriverRequest;
import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.error.ErrorCodes;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.DriverProfileRepository;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import com.example.Brag.user.VehicleType;
import com.example.Brag.user.dto.DriverProfileResponse;
import java.sql.SQLException;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;

@ExtendWith(MockitoExtension.class)
class AdminDriverServiceTest {

    @Mock
    private ApplicationEventPublisher events;

    @Mock
    private UserRepository userRepository;

    @Mock
    private DriverProfileRepository driverProfileRepository;

    private AdminDriverService service;

    @BeforeEach
    void setUp() {
        service = new AdminDriverService(userRepository, driverProfileRepository, new BCryptPasswordEncoder(4), events);
    }

    // ---------- Tạo tài xế (UC-03)

    @Test
    void createDriver_createsUnapprovedOfflineDriver() {
        when(userRepository.existsByEmailIgnoreCase("d1@brag.local")).thenReturn(false);
        when(driverProfileRepository.existsByNormalizedPlate("29K-123.45")).thenReturn(false);
        when(userRepository.saveAndFlush(any(User.class))).thenAnswer(inv -> {
            User u = inv.getArgument(0);
            u.setId(13L);
            return u;
        });
        when(driverProfileRepository.saveAndFlush(any(DriverProfile.class))).thenAnswer(inv -> {
            DriverProfile p = inv.getArgument(0);
            p.setUserId(p.getUser().getId());
            return p;
        });

        DriverProfileResponse response = service.createDriver(request("D1@Brag.local", " 29k-123.45 "));

        ArgumentCaptor<User> user = ArgumentCaptor.forClass(User.class);
        verify(userRepository).saveAndFlush(user.capture());
        assertThat(user.getValue().getRole()).isEqualTo(Role.DRIVER);
        assertThat(user.getValue().getEmail()).isEqualTo("d1@brag.local");
        assertThat(user.getValue().getPasswordHash()).startsWith("$2a$");
        assertThat(response.userId()).isEqualTo(13L);
        assertThat(response.vehiclePlate()).isEqualTo("29K-123.45");
        assertThat(response.vehicleType()).isEqualTo(VehicleType.CAR_4);
        assertThat(response.approved()).isFalse();
        assertThat(response.online()).isFalse();
        assertThat(response.active()).isTrue();
        assertThat(response.location()).isNull();
    }

    @Test
    void createDriver_duplicateEmail_returns409() {
        when(userRepository.existsByEmailIgnoreCase("taixe1@brag.local")).thenReturn(true);

        assertApiError(() -> service.createDriver(request("taixe1@brag.local", "99Z-999.99")),
                HttpStatus.CONFLICT, ErrorCodes.EMAIL_ALREADY_EXISTS);
        verify(userRepository, never()).saveAndFlush(any());
    }

    @Test
    void createDriver_samePlateWithSpacesAndLowercase_returns409() {
        when(userRepository.existsByEmailIgnoreCase("d2@brag.local")).thenReturn(false);
        // "29a 111.11" và "29A111.11" cùng chuẩn hóa thành "29A111.11"
        when(driverProfileRepository.existsByNormalizedPlate("29A111.11")).thenReturn(true);

        assertApiError(() -> service.createDriver(request("d2@brag.local", "29a 111.11")),
                HttpStatus.CONFLICT, ErrorCodes.PLATE_ALREADY_EXISTS);
        verify(userRepository, never()).saveAndFlush(any());
    }

    @Test
    void createDriver_concurrentDuplicatePlate_caughtByUniqueIndex() {
        when(userRepository.existsByEmailIgnoreCase(any())).thenReturn(false);
        when(driverProfileRepository.existsByNormalizedPlate(any())).thenReturn(false);
        when(userRepository.saveAndFlush(any(User.class))).thenAnswer(inv -> inv.getArgument(0));
        when(driverProfileRepository.saveAndFlush(any(DriverProfile.class))).thenThrow(
                new DataIntegrityViolationException("could not execute statement", new SQLException(
                        "duplicate key value violates unique constraint \"ux_driver_plate\"")));

        assertApiError(() -> service.createDriver(request("d3@brag.local", "30A-000.01")),
                HttpStatus.CONFLICT, ErrorCodes.PLATE_ALREADY_EXISTS);
    }

    @Test
    void createDriver_concurrentDuplicateEmail_caughtByUniqueIndex() {
        when(userRepository.existsByEmailIgnoreCase(any())).thenReturn(false);
        when(driverProfileRepository.existsByNormalizedPlate(any())).thenReturn(false);
        when(userRepository.saveAndFlush(any(User.class))).thenThrow(
                new DataIntegrityViolationException("could not execute statement", new SQLException(
                        "duplicate key value violates unique constraint \"ux_users_email\"")));

        assertApiError(() -> service.createDriver(request("d4@brag.local", "30A-000.02")),
                HttpStatus.CONFLICT, ErrorCodes.EMAIL_ALREADY_EXISTS);
    }

    @Test
    void normalizePlate_removesAllSpacesAndUppercases() {
        assertThat(AdminDriverService.normalizePlate(" 29a 111 .11 ")).isEqualTo("29A111.11");
    }

    // ---------- Duyệt, thu hồi duyệt

    @Test
    void approve_setsApprovedTrue() {
        DriverProfile profile = profile(11L, false, false);
        when(driverProfileRepository.findById(11L)).thenReturn(Optional.of(profile));

        DriverProfileResponse response = service.setApproval(11L, true);

        assertThat(response.approved()).isTrue();
        assertThat(profile.isApproved()).isTrue();
        verify(events).publishEvent(new DriverApprovedEvent(11L));
    }

    @Test
    void approveAlreadyApprovedDriver_doesNotNotifyAgain() {
        DriverProfile profile = profile(5L, true, true);
        when(driverProfileRepository.findById(5L)).thenReturn(Optional.of(profile));

        service.setApproval(5L, true);

        verify(events, never()).publishEvent(any(Object.class));
    }

    @Test
    void revokeApproval_alsoForcesDriverOffline() {
        DriverProfile profile = profile(5L, true, true);
        when(driverProfileRepository.findById(5L)).thenReturn(Optional.of(profile));

        DriverProfileResponse response = service.setApproval(5L, false);

        assertThat(response.approved()).isFalse();
        assertThat(response.online()).isFalse();
        assertThat(profile.isOnline()).isFalse();
        verify(events, never()).publishEvent(any(Object.class));
    }

    @Test
    void approve_unknownDriver_returns404() {
        when(driverProfileRepository.findById(999L)).thenReturn(Optional.empty());

        assertApiError(() -> service.setApproval(999L, true), HttpStatus.NOT_FOUND, ErrorCodes.NOT_FOUND);
    }

    private static CreateDriverRequest request(String email, String plate) {
        return new CreateDriverRequest(email, "Brag@123", "Tài Xế Mới", "0911222333", plate, VehicleType.CAR_4);
    }

    private static DriverProfile profile(Long id, boolean approved, boolean online) {
        User user = new User("taixe" + id + "@brag.local", "hash", "Tài xế " + id, "0910000000", Role.DRIVER);
        user.setId(id);
        DriverProfile profile = new DriverProfile(user, "30G-777.77", VehicleType.CAR_4);
        profile.setUserId(id);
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
