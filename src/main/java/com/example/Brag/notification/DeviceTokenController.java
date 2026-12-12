package com.example.Brag.notification;

import com.example.Brag.auth.security.AuthUser;
import com.example.Brag.notification.dto.DeleteFcmTokenRequest;
import com.example.Brag.notification.dto.RegisterFcmTokenRequest;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/** Đăng ký và xóa token FCM của thiết bị (Postman 08, FR-31). */
@RestController
@RequestMapping("/api/v1/devices/fcm-token")
public class DeviceTokenController {

    private final DeviceTokenRepository deviceTokens;

    public DeviceTokenController(DeviceTokenRepository deviceTokens) {
        this.deviceTokens = deviceTokens;
    }

    /** Gọi sau khi đăng nhập và khi Firebase cấp token mới. Token đã thuộc người khác thì chuyển sang người này. */
    @PutMapping
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void register(@AuthenticationPrincipal AuthUser me, @Valid @RequestBody RegisterFcmTokenRequest request) {
        DevicePlatform platform = request.platform() == null ? DevicePlatform.ANDROID : request.platform();
        deviceTokens.upsert(me.id(), request.token().trim(), platform);
    }

    /** Gọi khi đăng xuất. Luôn trả 204, kể cả khi token không có (gọi lại nhiều lần không lỗi). */
    @DeleteMapping
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@AuthenticationPrincipal AuthUser me, @Valid @RequestBody DeleteFcmTokenRequest request) {
        deviceTokens.delete(me.id(), request.token().trim());
    }
}
