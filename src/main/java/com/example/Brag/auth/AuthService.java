package com.example.Brag.auth;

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
import java.util.Locale;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class AuthService {

    private final UserRepository userRepository;
    private final PasswordEncoder passwordEncoder;
    private final JwtService jwtService;

    public AuthService(UserRepository userRepository, PasswordEncoder passwordEncoder, JwtService jwtService) {
        this.userRepository = userRepository;
        this.passwordEncoder = passwordEncoder;
        this.jwtService = jwtService;
    }

    /**
     * UC-01: hành khách tự đăng ký. Tài xế không tự đăng ký được, do Admin tạo (UC-03).
     * Email lưu chữ thường để so trùng không phân biệt hoa thường.
     */
    @Transactional
    public UserResponse register(RegisterRequest request) {
        String email = normalizeEmail(request.email());
        if (userRepository.existsByEmailIgnoreCase(email)) {
            throw emailExists();
        }
        User user = new User(email, passwordEncoder.encode(request.password()),
                request.fullName().trim(), request.phone(), Role.PASSENGER);
        try {
            return UserResponse.from(userRepository.saveAndFlush(user));
        } catch (DataIntegrityViolationException e) {
            // Hai request đăng ký cùng email đến cùng lúc: unique index ux_users_email chặn request thứ hai
            throw emailExists();
        }
    }

    /**
     * UC-02. Sai email và sai mật khẩu trả cùng một lỗi để không lộ email nào đã đăng ký.
     * Chỉ báo "bị khóa" khi mật khẩu đúng.
     */
    @Transactional(readOnly = true)
    public LoginResponse login(LoginRequest request) {
        User user = userRepository.findByEmailIgnoreCase(normalizeEmail(request.email()))
                .filter(u -> passwordEncoder.matches(request.password(), u.getPasswordHash()))
                .orElseThrow(() -> ApiException.unauthorized(ErrorCodes.BAD_CREDENTIALS,
                        "Email hoặc mật khẩu không đúng"));
        if (!user.isActive()) {
            throw new ApiException(HttpStatus.FORBIDDEN, ErrorCodes.ACCOUNT_LOCKED, "Tài khoản đã bị khóa");
        }
        String token = jwtService.issue(user.getId(), user.getRole());
        return LoginResponse.bearer(token, jwtService.expiresInSeconds(), user);
    }

    static String normalizeEmail(String email) {
        return email.trim().toLowerCase(Locale.ROOT);
    }

    private static ApiException emailExists() {
        return ApiException.conflict(ErrorCodes.EMAIL_ALREADY_EXISTS, "Email đã được sử dụng");
    }
}
