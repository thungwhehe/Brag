package com.example.Brag.dispatch;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

/** Reads the driver's finalized offer outcomes from the previous seven days. */
@Repository
public class DriverRejectionRateRepository {

    private static final String FIND_SEVEN_DAY_REJECTION_RATE = """
            SELECT COALESCE(
                COUNT(*) FILTER (WHERE result IN ('REJECTED', 'TIMEOUT'))::double precision
                    / NULLIF(COUNT(*) FILTER (WHERE result IN ('ACCEPTED', 'REJECTED', 'TIMEOUT')), 0),
                0.0
            )
            FROM ride_dispatch_attempts
            WHERE driver_id = ?
              AND offered_at >= now() - INTERVAL '7 days'
            """;

    private final JdbcTemplate jdbcTemplate;

    public DriverRejectionRateRepository(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    /**
     * Returns (rejected + timed out offers) / finalized offers, in the range [0, 1].
     * Pending and cancelled offers are excluded; a driver with no finalized offers has rate 0.
     */
    public double findSevenDayRejectionRate(Long driverId) {
        Double rate = jdbcTemplate.queryForObject(
                FIND_SEVEN_DAY_REJECTION_RATE,
                Double.class,
                driverId
        );
        return rate == null ? 0.0 : rate;
    }
}
