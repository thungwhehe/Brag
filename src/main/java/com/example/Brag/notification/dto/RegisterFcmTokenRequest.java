package com.example.Brag.notification.dto;

import com.example.Brag.notification.DevicePlatform;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/** Body của PUT /api/v1/devices/fcm-token. Thiếu {@code platform} thì coi là ANDROID. */
public record RegisterFcmTokenRequest(
        @NotBlank(message = "Thiếu token FCM")
        @Size(max = 512, message = "Token FCM dài tối đa 512 ký tự")
        String token,

        DevicePlatform platform) {
}
