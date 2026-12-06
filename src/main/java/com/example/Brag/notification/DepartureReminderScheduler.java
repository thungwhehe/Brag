package com.example.Brag.notification;

import java.time.Instant;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.EnableScheduling;
import org.springframework.scheduling.annotation.Scheduled;

/**
 * Chạy {@link DepartureReminderService} mỗi 5 phút. Tắt bằng
 * {@code brag.notification.departure-reminder.enabled=false} (integration test tắt để không chen vào dữ liệu test).
 */
@Configuration
@EnableScheduling
@ConditionalOnProperty(name = "brag.notification.departure-reminder.enabled", havingValue = "true",
        matchIfMissing = true)
class DepartureReminderScheduler {

    private static final Logger log = LoggerFactory.getLogger(DepartureReminderScheduler.class);

    private final DepartureReminderService reminders;

    DepartureReminderScheduler(DepartureReminderService reminders) {
        this.reminders = reminders;
    }

    @Scheduled(fixedDelayString = "${brag.notification.departure-reminder.interval:PT5M}",
            initialDelayString = "${brag.notification.departure-reminder.initial-delay:PT1M}")
    void run() {
        int sent = reminders.sendDueReminders(Instant.now());
        if (sent > 0) {
            log.info("Đã gửi {} thông báo nhắc chuyến ghép sắp khởi hành", sent);
        }
    }
}
