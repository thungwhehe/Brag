package com.example.Brag.auth.security;

import com.example.Brag.user.Role;
import io.jsonwebtoken.Claims;
import io.jsonwebtoken.JwtException;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Date;
import java.util.Optional;
import javax.crypto.SecretKey;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

/**
 * Tạo và kiểm tra access token (HS256). Payload: sub = userId, role = vai trò, iat, exp.
 *
 * <p>Khóa ký lấy từ biến môi trường JWT_SECRET (tối thiểu 32 byte). Dùng chung cho REST và STOMP CONNECT.
 */
@Service
public class JwtService {

    private static final int MIN_SECRET_BYTES = 32;

    private final SecretKey key;
    private final Duration expiration;
    private final Clock clock;

    @Autowired
    public JwtService(@Value("${brag.jwt.secret}") String secret,
                      @Value("${brag.jwt.expiration:PT24H}") Duration expiration) {
        this(secret, expiration, Clock.systemUTC());
    }

    JwtService(String secret, Duration expiration, Clock clock) {
        byte[] bytes = secret.getBytes(StandardCharsets.UTF_8);
        if (bytes.length < MIN_SECRET_BYTES) {
            throw new IllegalStateException(
                    "brag.jwt.secret (JWT_SECRET) phải dài tối thiểu " + MIN_SECRET_BYTES + " byte");
        }
        this.key = Keys.hmacShaKeyFor(bytes);
        this.expiration = expiration;
        this.clock = clock;
    }

    public String issue(Long userId, Role role) {
        Instant now = clock.instant();
        return Jwts.builder()
                .subject(String.valueOf(userId))
                .claim("role", role.name())
                .issuedAt(Date.from(now))
                .expiration(Date.from(now.plus(expiration)))
                .signWith(key)
                .compact();
    }

    /** Token hợp lệ thì trả claims; sai chữ ký, hết hạn hoặc sai định dạng thì trả rỗng. */
    public Optional<JwtClaims> parse(String token) {
        try {
            Claims claims = Jwts.parser()
                    .verifyWith(key)
                    .clock(() -> Date.from(clock.instant()))
                    .build()
                    .parseSignedClaims(token)
                    .getPayload();
            return Optional.of(new JwtClaims(
                    Long.valueOf(claims.getSubject()),
                    Role.valueOf(claims.get("role", String.class))));
        } catch (JwtException | IllegalArgumentException | NullPointerException e) {
            return Optional.empty();
        }
    }

    /** Số giây token còn hiệu lực kể từ lúc cấp, trả trong trường expiresIn của API đăng nhập. */
    public long expiresInSeconds() {
        return expiration.toSeconds();
    }

    public record JwtClaims(Long userId, Role role) {
    }
}
