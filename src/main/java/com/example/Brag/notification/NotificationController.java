package com.example.Brag.notification;

import com.example.Brag.auth.security.AuthUser;
import com.example.Brag.common.web.PageResponse;
import com.example.Brag.notification.dto.NotificationResponse;
import com.example.Brag.notification.dto.ReadAllResponse;
import com.example.Brag.notification.dto.UnreadCountResponse;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/** Thông báo của người đang đăng nhập (Postman 08, FR-30). Mọi vai trò đều dùng được. */
@RestController
@RequestMapping("/api/v1/notifications")
public class NotificationController {

    private final NotificationService notificationService;

    public NotificationController(NotificationService notificationService) {
        this.notificationService = notificationService;
    }

    @GetMapping
    public PageResponse<NotificationResponse> list(@AuthenticationPrincipal AuthUser me,
                                                   @RequestParam(defaultValue = "false") boolean unreadOnly,
                                                   @RequestParam(defaultValue = "0") int page,
                                                   @RequestParam(defaultValue = "20") int size) {
        return notificationService.list(me.id(), unreadOnly, page, size);
    }

    @GetMapping("/unread-count")
    public UnreadCountResponse unreadCount(@AuthenticationPrincipal AuthUser me) {
        return new UnreadCountResponse(notificationService.unreadCount(me.id()));
    }

    @PatchMapping("/{notificationId}/read")
    public NotificationResponse markRead(@AuthenticationPrincipal AuthUser me, @PathVariable Long notificationId) {
        return notificationService.markRead(me.id(), notificationId);
    }

    @PostMapping("/read-all")
    public ReadAllResponse markAllRead(@AuthenticationPrincipal AuthUser me) {
        return new ReadAllResponse(notificationService.markAllRead(me.id()));
    }
}
