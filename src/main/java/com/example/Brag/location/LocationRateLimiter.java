package com.example.Brag.location;

import io.github.bucket4j.Bandwidth;
import io.github.bucket4j.Bucket;
import java.time.Duration;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import org.springframework.stereotype.Component;

/**
 * NFR-08: mỗi tài xế tối đa 30 request/phút cho API cập nhật vị trí.
 *
 * <p>Mỗi tài xế có một {@link Bucket} riêng, nạp lại đều (greedy) 30 token mỗi phút,
 * tương đương 1 token mỗi 2 giây.
 */
@Component
public class LocationRateLimiter {

    static final int REQUESTS_PER_MINUTE = 30;

    private final Map<Long, Bucket> buckets = new ConcurrentHashMap<>();

    /** Trả false khi tài xế đã dùng hết 30 request trong cửa sổ một phút. */
    public boolean tryConsume(Long driverId) {
        return buckets.computeIfAbsent(driverId, id -> newBucket()).tryConsume(1);
    }

    private static Bucket newBucket() {
        return Bucket.builder()
                .addLimit(Bandwidth.builder()
                        .capacity(REQUESTS_PER_MINUTE)
                        .refillGreedy(REQUESTS_PER_MINUTE, Duration.ofMinutes(1))
                        .build())
                .build();
    }
}
