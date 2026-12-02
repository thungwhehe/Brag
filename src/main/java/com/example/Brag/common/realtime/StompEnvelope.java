package com.example.Brag.common.realtime;

import java.time.Instant;
import java.util.UUID;

/**
 * Lớp vỏ chung cho mọi tin nhắn server gửi qua STOMP (docs/contracts/STOMP.md mục 2):
 * {@code {type, version, id, sentAt, payload}}. Client đọc {@code type} để xử lý và bỏ qua tin trùng {@code id}.
 *
 * <p>Dùng chung cho mọi kênh, ví dụ {@code RIDE_OFFER}, {@code RIDE_STATUS_CHANGED}, {@code NOTIFICATION_CREATED}.
 */
public record StompEnvelope<T>(String type, int version, String id, Instant sentAt, T payload) {

    /** Tạo vỏ version 1 với id ngẫu nhiên và thời điểm gửi là bây giờ. */
    public static <T> StompEnvelope<T> of(String type, T payload) {
        return new StompEnvelope<>(type, 1, UUID.randomUUID().toString(), Instant.now(), payload);
    }
}
