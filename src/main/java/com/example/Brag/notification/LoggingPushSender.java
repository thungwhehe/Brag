package com.example.Brag.notification;

import java.util.List;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

/** PushSender tạm: chưa có Firebase nên chỉ ghi log số thiết bị sẽ nhận push. */
@Component
class LoggingPushSender implements PushSender {

    private static final Logger log = LoggerFactory.getLogger(LoggingPushSender.class);

    @Override
    public void send(List<String> tokens, String title, String body, NotificationType type, Long refId) {
        if (!tokens.isEmpty()) {
            log.info("Push {} (ref {}) tới {} thiết bị: {}", type, refId, tokens.size(), title);
        }
    }
}
