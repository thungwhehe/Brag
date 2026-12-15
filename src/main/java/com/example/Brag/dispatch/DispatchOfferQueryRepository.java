package com.example.Brag.dispatch;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.HashSet;
import java.util.Optional;
import java.util.Set;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

/** Read model for the reconnect endpoint and the matching STOMP offer payload. */
@Repository
public class DispatchOfferQueryRepository {

    private static final String FIND_CURRENT = """
            SELECT a.id AS offer_id,
                   a.ride_id,
                   r.pickup_lat,
                   r.pickup_lng,
                   r.pickup_address,
                   r.dropoff_lat,
                   r.dropoff_lng,
                   r.dropoff_address,
                   a.distance_km AS pickup_distance_km,
                   r.distance_km AS trip_distance_km,
                   r.fare,
                   r.surge_multiplier,
                   p.full_name AS passenger_name,
                   a.offered_at,
                   a.expires_at,
                   CEIL(EXTRACT(EPOCH FROM (a.expires_at - CAST(? AS timestamptz))))::bigint AS ttl_seconds
            FROM ride_dispatch_attempts a
            JOIN rides r ON r.id = a.ride_id
            JOIN users p ON p.id = r.passenger_id
            WHERE a.driver_id = ?
              AND a.result = 'PENDING'
              AND r.status = 'DISPATCHING'
              AND a.expires_at > CAST(? AS timestamptz)
            ORDER BY a.offered_at DESC, a.id DESC
            LIMIT 1
            """;

    private final JdbcTemplate jdbcTemplate;

    public DispatchOfferQueryRepository(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    /**
     * Tài xế đang giữ một lời mời PENDING (của bất kỳ chuyến nào). DB chỉ cho mỗi tài xế một lời mời
     * PENDING (ux_attempt_pending_driver), nên Cascade bỏ qua những tài xế này khi chọn ứng viên.
     */
    public Set<Long> findDriverIdsWithPendingOffer() {
        return new HashSet<>(jdbcTemplate.queryForList(
                "SELECT driver_id FROM ride_dispatch_attempts WHERE result = 'PENDING'", Long.class));
    }

    public Optional<CurrentOfferResponse> findCurrentForDriver(Long driverId, Instant now) {
        Timestamp at = Timestamp.from(now);
        return jdbcTemplate.query(FIND_CURRENT, resultSet -> {
            if (!resultSet.next()) {
                return Optional.empty();
            }
            return Optional.of(new CurrentOfferResponse(
                    resultSet.getLong("offer_id"),
                    resultSet.getLong("ride_id"),
                    new CurrentOfferResponse.Point(resultSet.getDouble("pickup_lat"),
                            resultSet.getDouble("pickup_lng"), resultSet.getString("pickup_address")),
                    new CurrentOfferResponse.Point(resultSet.getDouble("dropoff_lat"),
                            resultSet.getDouble("dropoff_lng"), resultSet.getString("dropoff_address")),
                    resultSet.getBigDecimal("pickup_distance_km"),
                    resultSet.getBigDecimal("trip_distance_km"),
                    resultSet.getLong("fare"),
                    resultSet.getBigDecimal("surge_multiplier"),
                    "VND",
                    new CurrentOfferResponse.Passenger(resultSet.getString("passenger_name")),
                    resultSet.getTimestamp("offered_at").toInstant(),
                    resultSet.getTimestamp("expires_at").toInstant(),
                    resultSet.getLong("ttl_seconds")));
        }, at, driverId, at);
    }
}
