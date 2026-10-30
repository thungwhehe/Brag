package com.example.Brag.auth.security;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.example.Brag.user.Role;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Date;
import org.junit.jupiter.api.Test;

/** Unit test thuần cho JwtService, không dựng Spring context. */
class JwtServiceTest {

    private static final String SECRET = "test-secret-test-secret-test-secret-123";
    private static final Instant T0 = Instant.parse("2026-11-03T02:00:00Z");

    private final JwtService jwt = new JwtService(SECRET, Duration.ofHours(24), clockAt(T0));

    @Test
    void issueThenParse_returnsUserIdAndRole() {
        String token = jwt.issue(5L, Role.DRIVER);

        assertThat(jwt.parse(token)).hasValueSatisfying(claims -> {
            assertThat(claims.userId()).isEqualTo(5L);
            assertThat(claims.role()).isEqualTo(Role.DRIVER);
        });
    }

    @Test
    void expiresInSeconds_is24Hours() {
        assertThat(jwt.expiresInSeconds()).isEqualTo(86_400);
    }

    @Test
    void tokenStillValidJustBeforeExpiry() {
        String token = jwt.issue(1L, Role.ADMIN);
        JwtService later = new JwtService(SECRET, Duration.ofHours(24), clockAt(T0.plus(Duration.ofHours(23))));

        assertThat(later.parse(token)).isPresent();
    }

    @Test
    void expiredToken_isRejected() {
        String token = jwt.issue(1L, Role.ADMIN);
        JwtService later = new JwtService(SECRET, Duration.ofHours(24), clockAt(T0.plus(Duration.ofHours(25))));

        assertThat(later.parse(token)).isEmpty();
    }

    @Test
    void tokenSignedWithAnotherSecret_isRejected() {
        JwtService other = new JwtService("another-secret-another-secret-another-1", Duration.ofHours(24),
                clockAt(T0));

        assertThat(jwt.parse(other.issue(1L, Role.ADMIN))).isEmpty();
    }

    @Test
    void tamperedPayload_isRejected() {
        String[] parts = jwt.issue(2L, Role.PASSENGER).split("\\.");
        // Đổi payload sang role ADMIN nhưng giữ chữ ký cũ
        String fakePayload = java.util.Base64.getUrlEncoder().withoutPadding()
                .encodeToString("{\"sub\":\"2\",\"role\":\"ADMIN\"}".getBytes());

        assertThat(jwt.parse(parts[0] + "." + fakePayload + "." + parts[2])).isEmpty();
    }

    @Test
    void garbageOrEmptyToken_isRejected() {
        assertThat(jwt.parse("not-a-jwt")).isEmpty();
        assertThat(jwt.parse("")).isEmpty();
    }

    @Test
    void tokenWithoutRole_isRejected() {
        String token = Jwts.builder()
                .subject("2")
                .issuedAt(Date.from(T0))
                .expiration(Date.from(T0.plus(Duration.ofHours(1))))
                .signWith(Keys.hmacShaKeyFor(SECRET.getBytes(StandardCharsets.UTF_8)))
                .compact();

        assertThat(jwt.parse(token)).isEmpty();
    }

    @Test
    void tokenWithUnknownRole_isRejected() {
        String token = Jwts.builder()
                .subject("2")
                .claim("role", "SUPERUSER")
                .expiration(Date.from(T0.plus(Duration.ofHours(1))))
                .signWith(Keys.hmacShaKeyFor(SECRET.getBytes(StandardCharsets.UTF_8)))
                .compact();

        assertThat(jwt.parse(token)).isEmpty();
    }

    @Test
    void shortSecret_failsFastAtStartup() {
        assertThatThrownBy(() -> new JwtService("too-short", Duration.ofHours(24), Clock.systemUTC()))
                .isInstanceOf(IllegalStateException.class)
                .hasMessageContaining("JWT_SECRET");
    }

    private static Clock clockAt(Instant instant) {
        return Clock.fixed(instant, ZoneOffset.UTC);
    }
}
