package com.example.Brag.admin;

import com.example.Brag.admin.dto.AdminRideDetailResponse.DispatchAttempt;
import com.example.Brag.admin.dto.AdminRideResponse;
import com.example.Brag.dispatch.RideStatus;
import com.example.Brag.user.VehicleType;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Repository;

/**
 * Đọc lịch sử chuyến cho Admin (FR-16) thẳng từ bảng {@code rides} và {@code ride_dispatch_attempts}.
 *
 * <p>Chỉ đọc, không dùng entity: entity {@code Ride} thuộc module ride (TV3), còn lời mời thuộc
 * dispatch (TV2). Đọc bằng SQL giúp Admin không phụ thuộc và không xung đột với hai module đó.
 */
@Repository
class AdminRideQueryRepository {

    private static final String SELECT_RIDE = """
            SELECT r.id, r.status, r.pickup_lat, r.pickup_lng, r.pickup_address,
                   r.dropoff_lat, r.dropoff_lng, r.dropoff_address, r.distance_km, r.surge_multiplier,
                   r.fare, r.search_radius_km, r.cancel_reason, r.created_at, r.accepted_at,
                   r.arrived_at, r.started_at, r.completed_at, r.cancelled_at,
                   p.id AS passenger_id, p.full_name AS passenger_name, p.phone AS passenger_phone,
                   d.id AS driver_id, d.full_name AS driver_name, d.phone AS driver_phone,
                   dp.vehicle_plate, dp.vehicle_type
            FROM rides r
            JOIN users p ON p.id = r.passenger_id
            LEFT JOIN users d ON d.id = r.driver_id
            LEFT JOIN driver_profiles dp ON dp.user_id = r.driver_id
            """;

    private final NamedParameterJdbcTemplate jdbc;

    AdminRideQueryRepository(NamedParameterJdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /**
     * Lọc theo trạng thái và khoảng thời gian tạo [createdFrom, createdBefore). Tham số null thì bỏ qua.
     * Điều kiện ghép động để PostgreSQL không phải đoán kiểu của tham số null.
     */
    List<AdminRideResponse> find(RideStatus status, Instant createdFrom, Instant createdBefore,
                                 int limit, long offset) {
        MapSqlParameterSource params = new MapSqlParameterSource();
        String sql = SELECT_RIDE + where(status, createdFrom, createdBefore, params)
                + " ORDER BY r.created_at DESC, r.id DESC LIMIT :limit OFFSET :offset";
        params.addValue("limit", limit).addValue("offset", offset);
        return jdbc.query(sql, params, (rs, i) -> mapRide(rs));
    }

    long count(RideStatus status, Instant createdFrom, Instant createdBefore) {
        MapSqlParameterSource params = new MapSqlParameterSource();
        Long total = jdbc.queryForObject("SELECT count(*) FROM rides r"
                + where(status, createdFrom, createdBefore, params), params, Long.class);
        return total == null ? 0 : total;
    }

    Optional<AdminRideResponse> findById(long rideId) {
        return jdbc.query(SELECT_RIDE + " WHERE r.id = :id", new MapSqlParameterSource("id", rideId),
                (rs, i) -> mapRide(rs)).stream().findFirst();
    }

    /** Toàn bộ lời mời của chuyến theo thứ tự mời; {@code offerId} là id của dòng lời mời. */
    List<DispatchAttempt> findDispatchAttempts(long rideId) {
        return jdbc.query("""
                SELECT a.id, a.driver_id, u.full_name, a.radius_km, a.distance_km, a.score,
                       a.offered_at, a.expires_at, a.responded_at, a.result
                FROM ride_dispatch_attempts a
                JOIN users u ON u.id = a.driver_id
                WHERE a.ride_id = :id
                ORDER BY a.offered_at, a.id
                """, new MapSqlParameterSource("id", rideId), (rs, i) -> new DispatchAttempt(
                rs.getLong("id"),
                rs.getLong("driver_id"),
                rs.getString("full_name"),
                rs.getInt("radius_km"),
                rs.getDouble("distance_km"),
                rs.getDouble("score"),
                instant(rs, "offered_at"),
                instant(rs, "expires_at"),
                instant(rs, "responded_at"),
                rs.getString("result")));
    }

    private static String where(RideStatus status, Instant createdFrom, Instant createdBefore,
                                MapSqlParameterSource params) {
        List<String> conditions = new ArrayList<>();
        if (status != null) {
            conditions.add("r.status = :status");
            params.addValue("status", status.name());
        }
        if (createdFrom != null) {
            conditions.add("r.created_at >= :createdFrom");
            params.addValue("createdFrom", Timestamp.from(createdFrom));
        }
        if (createdBefore != null) {
            conditions.add("r.created_at < :createdBefore");
            params.addValue("createdBefore", Timestamp.from(createdBefore));
        }
        return conditions.isEmpty() ? "" : " WHERE " + String.join(" AND ", conditions);
    }

    private static AdminRideResponse mapRide(ResultSet rs) throws SQLException {
        long driverId = rs.getLong("driver_id");
        AdminRideResponse.Driver driver = rs.wasNull() ? null : new AdminRideResponse.Driver(
                driverId,
                rs.getString("driver_name"),
                rs.getString("driver_phone"),
                rs.getString("vehicle_plate"),
                rs.getString("vehicle_type") == null ? null : VehicleType.valueOf(rs.getString("vehicle_type")));
        return new AdminRideResponse(
                rs.getLong("id"),
                RideStatus.valueOf(rs.getString("status")),
                new AdminRideResponse.Passenger(rs.getLong("passenger_id"), rs.getString("passenger_name"),
                        rs.getString("passenger_phone")),
                driver,
                new AdminRideResponse.Location(rs.getDouble("pickup_lat"), rs.getDouble("pickup_lng"),
                        rs.getString("pickup_address")),
                new AdminRideResponse.Location(rs.getDouble("dropoff_lat"), rs.getDouble("dropoff_lng"),
                        rs.getString("dropoff_address")),
                rs.getDouble("distance_km"),
                rs.getDouble("surge_multiplier"),
                rs.getLong("fare"),
                AdminRideResponse.CURRENCY,
                rs.getInt("search_radius_km"),
                instant(rs, "created_at"),
                instant(rs, "accepted_at"),
                instant(rs, "arrived_at"),
                instant(rs, "started_at"),
                instant(rs, "completed_at"),
                instant(rs, "cancelled_at"),
                rs.getString("cancel_reason"));
    }

    private static Instant instant(ResultSet rs, String column) throws SQLException {
        Timestamp value = rs.getTimestamp(column);
        return value == null ? null : value.toInstant();
    }
}
