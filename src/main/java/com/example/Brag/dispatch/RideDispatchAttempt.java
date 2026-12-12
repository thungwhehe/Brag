package com.example.Brag.dispatch;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.PrePersist;
import jakarta.persistence.Table;
import java.math.BigDecimal;
import java.time.Instant;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

/** Một lời mời tài xế được lưu trong bảng do TV2 sở hữu. */
@Entity
@Table(name = "ride_dispatch_attempts")
@Getter
@Setter
@NoArgsConstructor
public class RideDispatchAttempt {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "ride_id", nullable = false)
    private Long rideId;

    @Column(name = "driver_id", nullable = false)
    private Long driverId;

    @Column(name = "radius_km", nullable = false)
    private Short radiusKm;

    @Column(name = "distance_km", nullable = false, precision = 6, scale = 2)
    private BigDecimal distanceKm;

    @Column(nullable = false, precision = 7, scale = 3)
    private BigDecimal score;

    @Column(name = "offered_at", nullable = false, updatable = false)
    private Instant offeredAt;

    @Column(name = "expires_at", nullable = false)
    private Instant expiresAt;

    @Column(name = "responded_at")
    private Instant respondedAt;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    private DispatchAttemptResult result = DispatchAttemptResult.PENDING;

    public RideDispatchAttempt(Long rideId, Long driverId, int radiusKm,
                               double distanceKm, double score, Instant offeredAt, Instant expiresAt) {
        this.rideId = rideId;
        this.driverId = driverId;
        this.radiusKm = (short) radiusKm;
        this.distanceKm = BigDecimal.valueOf(distanceKm);
        this.score = BigDecimal.valueOf(score);
        this.offeredAt = offeredAt;
        this.expiresAt = expiresAt;
        this.result = DispatchAttemptResult.PENDING;
    }

    @PrePersist
    void setOfferedAtIfMissing() {
        if (offeredAt == null) {
            offeredAt = Instant.now();
        }
    }
}
