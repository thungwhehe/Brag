package com.example.Brag.notification.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/** Body của DELETE /api/v1/devices/fcm-token (khi đăng xuất). */
public record DeleteFcmTokenRequest(
        @NotBlank(message = "Thiếu token FCM")
        @Size(max = 512, message = "Token FCM dài tối đa 512 ký tự")
        String token) {
}
