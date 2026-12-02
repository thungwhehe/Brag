package com.example.Brag.notification;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.realtime.StompEnvelope;
import com.example.Brag.common.web.PageResponse;
import com.example.Brag.notification.dto.NotificationResponse;
import java.time.Instant;
import java.util.EnumSet;
import java.util.Set;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

/**
 * Thông báo trong ứng dụng (FR-30) và push (FR-31).
 *
 * <p>Module khác không gọi thẳng service này: chúng phát sự kiện nghiệp vụ, {@link NotificationEventListener}
 * nghe ở AFTER_COMMIT rồi gọi {@link #notify}. Thông báo được lưu trước, sau khi lưu xong mới gửi STOMP
 * {@code NOTIFICATION_CREATED} tới {@code /user/queue/notifications} và push, để app nhận tin là đọc được ngay.
 */
@Service
public class NotificationService {

    static final String STOMP_DESTINATION = "/queue/notifications";
    static final String STOMP_TYPE = "NOTIFICATION_CREATED";
    static final int MAX_PAGE_SIZE = 100;

    /** Các loại có push (chú thích trong V2__notifications.sql, FR-31). */
    static final Set<NotificationType> PUSH_TYPES = EnumSet.of(
            NotificationType.DRIVER_APPROVED,
            NotificationType.CARPOOL_BOOKING_CONFIRMED,
            NotificationType.CARPOOL_TRIP_CANCELLED,
            NotificationType.CARPOOL_DEPARTURE_SOON);

    private static final Logger log = LoggerFactory.getLogger(NotificationService.class);
    private static final int MAX_TITLE = 120;
    private static final int MAX_BODY = 500;

    private final NotificationRepository notifications;
    private final DeviceTokenRepository deviceTokens;
    private final SimpMessagingTemplate messaging;
    private final PushSender pushSender;

    public NotificationService(NotificationRepository notifications, DeviceTokenRepository deviceTokens,
                               SimpMessagingTemplate messaging, PushSender pushSender) {
        this.notifications = notifications;
        this.deviceTokens = deviceTokens;
        this.messaging = messaging;
        this.pushSender = pushSender;
    }

    /**
     * Lưu thông báo cho {@code userId} trong giao dịch riêng; sau khi commit thì gửi STOMP và push.
     * Giao dịch riêng để gọi được từ hàm nghe AFTER_COMMIT, và lỗi ở đây không kéo theo giao dịch của người gọi.
     * Lỗi khi gửi chỉ ghi log: thông báo đã lưu, app vẫn thấy khi gọi lại GET /notifications.
     */
    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public NotificationResponse notify(long userId, NotificationType type, String title, String body,
                                       NotificationRefType refType, Long refId) {
        Notification saved = notifications.save(new Notification(userId, type, truncate(title, MAX_TITLE),
                truncate(body, MAX_BODY), refType, refId));
        NotificationResponse response = NotificationResponse.from(saved);
        afterCommit(() -> deliver(userId, response));
        return response;
    }

    @Transactional(readOnly = true)
    public PageResponse<NotificationResponse> list(long userId, boolean unreadOnly, int page, int size) {
        PageRequest pageable = PageRequest.of(Math.max(page, 0), Math.clamp(size, 1, MAX_PAGE_SIZE),
                Sort.by(Sort.Order.desc("createdAt"), Sort.Order.desc("id")));
        Page<Notification> result = unreadOnly
                ? notifications.findByUserIdAndReadFalse(userId, pageable)
                : notifications.findByUserId(userId, pageable);
        return PageResponse.of(result, NotificationResponse::from);
    }

    @Transactional(readOnly = true)
    public long unreadCount(long userId) {
        return notifications.countByUserIdAndReadFalse(userId);
    }

    /** Thông báo của người khác trả 404 như không tồn tại, để không lộ id. */
    @Transactional
    public NotificationResponse markRead(long userId, long notificationId) {
        Notification notification = notifications.findByIdAndUserId(notificationId, userId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy thông báo"));
        notification.markRead(Instant.now());
        return NotificationResponse.from(notification);
    }

    @Transactional
    public int markAllRead(long userId) {
        return notifications.markAllRead(userId, Instant.now());
    }

    private void deliver(long userId, NotificationResponse notification) {
        try {
            messaging.convertAndSendToUser(String.valueOf(userId), STOMP_DESTINATION,
                    StompEnvelope.of(STOMP_TYPE, notification));
        } catch (RuntimeException e) {
            log.warn("Không gửi được STOMP thông báo {} tới user {}", notification.id(), userId, e);
        }
        if (PUSH_TYPES.contains(notification.type())) {
            try {
                pushSender.send(deviceTokens.findTokens(userId), notification.title(), notification.body(),
                        notification.type(), notification.refId());
            } catch (RuntimeException e) {
                log.warn("Không gửi được push thông báo {} tới user {}", notification.id(), userId, e);
            }
        }
    }

    private static void afterCommit(Runnable action) {
        if (TransactionSynchronizationManager.isSynchronizationActive()) {
            TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
                @Override
                public void afterCommit() {
                    action.run();
                }
            });
        } else {
            action.run();
        }
    }

    private static String truncate(String value, int max) {
        return value.length() <= max ? value : value.substring(0, max - 1) + "…";
    }
}
