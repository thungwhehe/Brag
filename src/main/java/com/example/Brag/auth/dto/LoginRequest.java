package com.example.Brag.auth.dto;

import jakarta.validation.constraints.NotBlank;

/** Body của POST /api/v1/auth/login (UC-02). */
public record LoginRequest(
        @NotBlank(message = "Email không được để trống") String email,
        @NotBlank(message = "Mật khẩu không được để trống") String password) {
}
