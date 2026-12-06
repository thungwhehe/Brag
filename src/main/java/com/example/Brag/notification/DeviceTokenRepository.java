package com.example.Brag.notification;

import java.util.List;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Repository;

/**
 * Token FCM theo thiết bị (bảng device_tokens, FR-31). Dùng SQL trực tiếp vì cần UPSERT:
 * một token chỉ thuộc một người, đăng nhập tài khoản khác trên cùng máy thì token chuyển sang người mới.
 */
@Repository
public class DeviceTokenRepository {

    private final NamedParameterJdbcTemplate jdbc;

    public DeviceTokenRepository(NamedParameterJdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** Lưu token cho user; token đã có (của người này hay người khác) thì gán lại cho user. */
    public void upsert(long userId, String token, DevicePlatform platform) {
        jdbc.update("""
                INSERT INTO device_tokens (user_id, fcm_token, platform)
                VALUES (:userId, :token, :platform)
                ON CONFLICT (fcm_token)
                DO UPDATE SET user_id = EXCLUDED.user_id, platform = EXCLUDED.platform, updated_at = now()
                """, new MapSqlParameterSource()
                .addValue("userId", userId)
                .addValue("token", token)
                .addValue("platform", platform.name()));
    }

    /** Xóa token của chính user (đăng xuất). Token không có hoặc của người khác thì không làm gì. */
    public int delete(long userId, String token) {
        return jdbc.update("DELETE FROM device_tokens WHERE fcm_token = :token AND user_id = :userId",
                new MapSqlParameterSource().addValue("userId", userId).addValue("token", token));
    }

    public List<String> findTokens(long userId) {
        return jdbc.queryForList("SELECT fcm_token FROM device_tokens WHERE user_id = :userId ORDER BY id",
                new MapSqlParameterSource("userId", userId), String.class);
    }
}
