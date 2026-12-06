package com.example.Brag.notification.dto;

import com.example.Brag.notification.Notification;
import com.example.Brag.notification.NotificationRefType;
import com.example.Brag.notification.NotificationType;
import java.time.Instant;

/** Một thông báo (Postman 08), cũng là payload của NOTIFICATION_CREATED (STOMP.md mục 4.4). */
public record NotificationResponse(
        Long id,
        NotificationType type,
        String title,
        String body,
        NotificationRefType refType,
        Long refId,
        boolean read,
        Instant createdAt) {

    public static NotificationResponse from(Notification n) {
        return new NotificationResponse(n.getId(), n.getType(), n.getTitle(), n.getBody(),
                n.getRefType(), n.getRefId(), n.isRead(), n.getCreatedAt());
    }
}
