package com.example.Brag.user.dto;

import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.fasterxml.jackson.annotation.JsonInclude;
import java.time.Instant;

/**
 * Thông tin tài khoản trả cho client (response của đăng ký và /users/me).
 *
 * @param driverProfile chỉ có khi role = DRIVER, các vai trò khác bỏ hẳn trường này khỏi JSON
 */
public record UserResponse(
        Long id,
        String email,
        String fullName,
        String phone,
        Role role,
        boolean active,
        Instant createdAt,
        @JsonInclude(JsonInclude.Include.NON_NULL) DriverProfileResponse driverProfile) {

    public static UserResponse from(User user) {
        return from(user, null);
    }

    public static UserResponse from(User user, DriverProfileResponse driverProfile) {
        return new UserResponse(user.getId(), user.getEmail(), user.getFullName(), user.getPhone(),
                user.getRole(), user.isActive(), user.getCreatedAt(), driverProfile);
    }
}
