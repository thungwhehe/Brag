package com.example.Brag.auth;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.example.Brag.auth.dto.LoginRequest;
import com.example.Brag.auth.dto.LoginResponse;
import com.example.Brag.auth.dto.RegisterRequest;
import com.example.Brag.auth.security.JwtService;
import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.error.ErrorCodes;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import com.example.Brag.user.dto.UserResponse;
import java.time.Duration;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;

@ExtendWith(MockitoExtension.class)
class AuthServiceTest {

    private static final String PASSWORD = "Brag@123";

    @Mock
    private UserRepository userRepository;

    // BCrypt cost 4 cho test chạy nhanh; code thật dùng mặc định 10
    private final PasswordEncoder passwordEncoder = new BCryptPasswordEncoder(4);
    private final JwtService jwtService =
            new JwtService("test-secret-test-secret-test-secret-123", Duration.ofHours(24));

    private AuthService authService;

    @BeforeEach
    void setUp() {
        authService = new AuthService(userRepository, passwordEncoder, jwtService);
    }

    // ---------- Đăng ký (UC-01)

    @Test
    void register_createsPassengerWithHashedPasswordAndLowercaseEmail() {
        when(userRepository.existsByEmailIgnoreCase("khach.moi@brag.local")).thenReturn(false);
        when(userRepository.saveAndFlush(any(User.class))).thenAnswer(inv -> {
            User u = inv.getArgument(0);
            u.setId(12L);
            return u;
        });

        UserResponse response = authService.register(
                new RegisterRequest("  Khach.Moi@Brag.LOCAL ", PASSWORD, " Khách Mới ", "0987654321"));

        ArgumentCaptor<User> saved = ArgumentCaptor.forClass(User.class);
        verify(userRepository).saveAndFlush(saved.capture());
        assertThat(saved.getValue().getEmail()).isEqualTo("khach.moi@brag.local");
        assertThat(saved.getValue().getPasswordHash()).isNotEqualTo(PASSWORD);
        assertThat(passwordEncoder.matches(PASSWORD, saved.getValue().getPasswordHash())).isTrue();
        assertThat(response.id()).isEqualTo(12L);
        assertThat(response.role()).isEqualTo(Role.PASSENGER);
        assertThat(response.fullName()).isEqualTo("Khách Mới");
        assertThat(response.active()).isTrue();
        assertThat(response.driverProfile()).isNull();
    }

    @Test
    void register_duplicateEmail_returns409() {
        when(userRepository.existsByEmailIgnoreCase("khach1@brag.local")).thenReturn(true);

        assertApiError(() -> authService.register(
                        new RegisterRequest("KHACH1@brag.local", PASSWORD, "Khách", "0987654321")),
                HttpStatus.CONFLICT, ErrorCodes.EMAIL_ALREADY_EXISTS);
        verify(userRepository, never()).saveAndFlush(any());
    }

    @Test
    void register_concurrentDuplicate_caughtByUniqueIndex_returns409() {
        when(userRepository.existsByEmailIgnoreCase("a@brag.local")).thenReturn(false);
        when(userRepository.saveAndFlush(any(User.class)))
                .thenThrow(new DataIntegrityViolationException("ux_users_email"));

        assertApiError(() -> authService.register(new RegisterRequest("a@brag.local", PASSWORD, "An", "0987654321")),
                HttpStatus.CONFLICT, ErrorCodes.EMAIL_ALREADY_EXISTS);
    }

    // ---------- Đăng nhập (UC-02)

    @Test
    void login_ok_returnsBearerTokenForThatUser() {
        User user = user(2L, "khach1@brag.local", Role.PASSENGER, true);
        when(userRepository.findByEmailIgnoreCase("khach1@brag.local")).thenReturn(Optional.of(user));

        LoginResponse response = authService.login(new LoginRequest("Khach1@Brag.local", PASSWORD));

        assertThat(response.tokenType()).isEqualTo("Bearer");
        assertThat(response.expiresIn()).isEqualTo(86_400);
        assertThat(response.user().id()).isEqualTo(2L);
        assertThat(response.user().role()).isEqualTo(Role.PASSENGER);
        assertThat(jwtService.parse(response.accessToken())).hasValueSatisfying(c -> {
            assertThat(c.userId()).isEqualTo(2L);
            assertThat(c.role()).isEqualTo(Role.PASSENGER);
        });
    }

    @Test
    void login_wrongPassword_returns401BadCredentials() {
        when(userRepository.findByEmailIgnoreCase("khach1@brag.local"))
                .thenReturn(Optional.of(user(2L, "khach1@brag.local", Role.PASSENGER, true)));

        assertApiError(() -> authService.login(new LoginRequest("khach1@brag.local", "sai-mat-khau")),
                HttpStatus.UNAUTHORIZED, ErrorCodes.BAD_CREDENTIALS);
    }

    @Test
    void login_unknownEmail_returnsSameErrorAsWrongPassword() {
        when(userRepository.findByEmailIgnoreCase("khong-co@brag.local")).thenReturn(Optional.empty());

        assertApiError(() -> authService.login(new LoginRequest("khong-co@brag.local", PASSWORD)),
                HttpStatus.UNAUTHORIZED, ErrorCodes.BAD_CREDENTIALS);
    }

    @Test
    void login_lockedAccount_correctPassword_returns403AccountLocked() {
        when(userRepository.findByEmailIgnoreCase("khach2@brag.local"))
                .thenReturn(Optional.of(user(3L, "khach2@brag.local", Role.PASSENGER, false)));

        assertApiError(() -> authService.login(new LoginRequest("khach2@brag.local", PASSWORD)),
                HttpStatus.FORBIDDEN, ErrorCodes.ACCOUNT_LOCKED);
    }

    @Test
    void login_lockedAccount_wrongPassword_doesNotRevealLock() {
        when(userRepository.findByEmailIgnoreCase("khach2@brag.local"))
                .thenReturn(Optional.of(user(3L, "khach2@brag.local", Role.PASSENGER, false)));

        assertApiError(() -> authService.login(new LoginRequest("khach2@brag.local", "sai-mat-khau")),
                HttpStatus.UNAUTHORIZED, ErrorCodes.BAD_CREDENTIALS);
    }

    private User user(Long id, String email, Role role, boolean active) {
        User u = new User(email, passwordEncoder.encode(PASSWORD), "Người dùng " + id, "0900000000", role);
        u.setId(id);
        u.setActive(active);
        return u;
    }

    private static void assertApiError(Runnable call, HttpStatus status, String code) {
        assertThatThrownBy(call::run)
                .isInstanceOfSatisfying(ApiException.class, ex -> {
                    assertThat(ex.getStatus()).isEqualTo(status);
                    assertThat(ex.getCode()).isEqualTo(code);
                });
    }
}
