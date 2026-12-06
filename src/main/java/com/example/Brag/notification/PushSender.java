package com.example.Brag.notification;

import java.util.List;

/**
 * Gửi push tới thiết bị (FR-31). Bản hiện tại ({@link LoggingPushSender}) chỉ ghi log; bản FCM thật thay bằng
 * một bean khác cùng interface khi có tài khoản Firebase, phần còn lại không phải sửa.
 */
public interface PushSender {

    void send(List<String> tokens, String title, String body, NotificationType type, Long refId);
}
