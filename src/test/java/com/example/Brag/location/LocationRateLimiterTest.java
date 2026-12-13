package com.example.Brag.location;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.Test;

class LocationRateLimiterTest {

    private final LocationRateLimiter limiter = new LocationRateLimiter();

    @Test
    void firstThirtyRequestsAllowed_thirtyFirstRejected() {
        for (int request = 1; request <= 30; request++) {
            assertThat(limiter.tryConsume(5L)).as("request %s", request).isTrue();
        }

        assertThat(limiter.tryConsume(5L)).isFalse();
    }

    @Test
    void bucketsAreIsolatedPerDriver() {
        for (int request = 1; request <= 30; request++) {
            limiter.tryConsume(5L);
        }

        assertThat(limiter.tryConsume(5L)).isFalse();
        assertThat(limiter.tryConsume(6L)).isTrue();
    }

    @Test
    void oneTokenRefillsAfterTwoSeconds() throws InterruptedException {
        for (int request = 1; request <= 30; request++) {
            limiter.tryConsume(7L);
        }
        assertThat(limiter.tryConsume(7L)).isFalse();

        Thread.sleep(2_500);

        assertThat(limiter.tryConsume(7L)).isTrue();
    }
}
