package com.example.Brag.notification;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.realtime.StompEnvelope;
import com.example.Brag.notification.dto.NotificationResponse;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.HttpStatus;
import org.springframework.messaging.simp.SimpMessagingTemplate;

@ExtendWith(MockitoExtension.class)
class NotificationServiceTest {

    @Mock
    private NotificationRepository notifications;
    @Mock
    private DeviceTokenRepository deviceTokens;
    @Mock
    private SimpMessagingTemplate messaging;
    @Mock
    private PushSender pushSender;

    private NotificationService service;

    @BeforeEach
    void setUp() {
        service = new NotificationService(notifications, deviceTokens, messaging, pushSender);
    }

    @Test
    void notify_savesThenSendsEnvelopeToUserQueue() {
        when(notifications.save(any(Notification.class))).thenAnswer(inv -> inv.getArgument(0));

        service.notify(7L, NotificationType.RIDE_COMPLETED, "Hoàn thành", "Chuyến đã xong",
                NotificationRefType.RIDE, 101L);

        @SuppressWarnings("unchecked")
        ArgumentCaptor<StompEnvelope<NotificationResponse>> sent = ArgumentCaptor.forClass(StompEnvelope.class);
        verify(messaging).convertAndSendToUser(eq("7"), eq("/queue/notifications"), sent.capture());
        assertThat(sent.getValue().type()).isEqualTo("NOTIFICATION_CREATED");
        assertThat(sent.getValue().version()).isEqualTo(1);
        assertThat(sent.getValue().id()).isNotBlank();
        assertThat(sent.getValue().payload().type()).isEqualTo(NotificationType.RIDE_COMPLETED);
        assertThat(sent.getValue().payload().refId()).isEqualTo(101L);
        assertThat(sent.getValue().payload().read()).isFalse();
        // RIDE_COMPLETED không nằm trong nhóm có push
        verify(pushSender, never()).send(any(), any(), any(), any(), any());
    }

    @Test
    void notify_pushTypeSendsToUserDevices() {
        when(notifications.save(any(Notification.class))).thenAnswer(inv -> inv.getArgument(0));
        when(deviceTokens.findTokens(5L)).thenReturn(List.of("tok-a", "tok-b"));

        service.notify(5L, NotificationType.DRIVER_APPROVED, "Đã duyệt", "Bật Sẵn sàng",
                NotificationRefType.DRIVER_PROFILE, 5L);

        verify(pushSender).send(List.of("tok-a", "tok-b"), "Đã duyệt", "Bật Sẵn sàng",
                NotificationType.DRIVER_APPROVED, 5L);
    }

    @Test
    void notify_stompFailureDoesNotFailCaller() {
        when(notifications.save(any(Notification.class))).thenAnswer(inv -> inv.getArgument(0));
        doThrow(new IllegalStateException("broker down")).when(messaging)
                .convertAndSendToUser(any(String.class), any(String.class), any(Object.class));

        NotificationResponse response = service.notify(5L, NotificationType.DRIVER_APPROVED, "Đã duyệt", "Nội dung",
                NotificationRefType.DRIVER_PROFILE, 5L);

        assertThat(response.title()).isEqualTo("Đã duyệt");
        verify(pushSender).send(any(), any(), any(), any(), any());
    }

    @Test
    void notify_truncatesTitleAndBodyToColumnLimits() {
        when(notifications.save(any(Notification.class))).thenAnswer(inv -> inv.getArgument(0));

        NotificationResponse response = service.notify(1L, NotificationType.RIDE_CANCELLED, "T".repeat(200),
                "B".repeat(800), null, null);

        assertThat(response.title()).hasSize(120).endsWith("…");
        assertThat(response.body()).hasSize(500).endsWith("…");
    }

    @Test
    void markRead_otherUsersNotification_returns404() {
        when(notifications.findByIdAndUserId(55L, 2L)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.markRead(2L, 55L))
                .isInstanceOfSatisfying(ApiException.class,
                        ex -> assertThat(ex.getStatus()).isEqualTo(HttpStatus.NOT_FOUND));
    }

    @Test
    void markRead_keepsFirstReadTime() {
        Notification n = new Notification(2L, NotificationType.RIDE_COMPLETED, "t", "b", null, null);
        when(notifications.findByIdAndUserId(55L, 2L)).thenReturn(Optional.of(n));

        service.markRead(2L, 55L);
        Instant firstRead = n.getReadAt();
        service.markRead(2L, 55L);

        assertThat(n.isRead()).isTrue();
        assertThat(n.getReadAt()).isEqualTo(firstRead);
    }

    @Test
    void tripRoute_formatsDepartureInVietnamTime() {
        assertThat(NotificationEventListener.tripRoute("Bách khoa", "Nội Bài", Instant.parse("2026-11-20T23:00:00Z")))
                .isEqualTo("Bách khoa → Nội Bài lúc 06:00 21/11");
    }

    @Test
    void rideFare_formatsVietnameseDong() {
        assertThat(RideNotificationListener.vnd(38_000)).isEqualTo("38.000đ");
        assertThat(RideNotificationListener.vnd(1_250_000)).isEqualTo("1.250.000đ");
    }

    @Test
    void markAllRead_returnsUpdatedCount() {
        when(notifications.markAllRead(anyLong(), any(Instant.class))).thenReturn(3);

        assertThat(service.markAllRead(2L)).isEqualTo(3);
    }
}
