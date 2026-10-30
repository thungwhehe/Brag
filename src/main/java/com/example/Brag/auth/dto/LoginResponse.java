package com.example.Brag.auth.dto;

import com.example.Brag.user.Role;
import com.example.Brag.user.User;

/** Response của POST /api/v1/auth/login. */
public record LoginResponse(String accessToken, String tokenType, long expiresIn, LoginUser user) {

    public record LoginUser(Long id, String email, String fullName, Role role) {

        public static LoginUser from(User user) {
            return new LoginUser(user.getId(), user.getEmail(), user.getFullName(), user.getRole());
        }
    }

    public static LoginResponse bearer(String accessToken, long expiresIn, User user) {
        return new LoginResponse(accessToken, "Bearer", expiresIn, LoginUser.from(user));
    }
}
