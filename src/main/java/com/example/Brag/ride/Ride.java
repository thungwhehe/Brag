package com.example.Brag.ride;

import com.example.Brag.dispatch.RideStatus;
import com.example.Brag.user.User;
import com.example.Brag.user.VehicleType;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.FetchType;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import jakarta.persistence.PrePersist;
import jakarta.persistence.PreUpdate;
import jakarta.persistence.Table;
import java.math.BigDecimal;
import java.time.Instant;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

/**
 * Bảng rides (owner: TV3). Trạng thái do {@link RideStatus} của TV2 điều khiển qua state machine.
 *
 * <p>Giá cước và hệ số cao điểm được chốt tại thời điểm tạo chuyến và không đổi sau đó (UC-11).
 */
@Entity
@Table(name = "rides")
@Getter
@Setter
@NoArgsConstructor
public class Ride {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "passenger_id", nullable = false)
    private User passenger;

    @ManyToOne(fetch = FetchType.LAZY)
    @JoinColumn(name = "driver_id")
    private User driver;

    @Column(name = "pickup_lat", nullable = false)
    private Double pickupLat;

    @Column(name = "pickup_lng", nullable = false)
    private Double pickupLng;

    @Column(name = "pickup_address", length = 255)
    private String pickupAddress;

    @Column(name = "dropoff_lat", nullable = false)
    private Double dropoffLat;

    @Column(name = "dropoff_lng", nullable = false)
    private Double dropoffLng;

    @Column(name = "dropoff_address", length = 255)
    private String dropoffAddress;

    @Column(name = "distance_km", nullable = false, precision = 6, scale = 2)
    private BigDecimal distanceKm;

    @Column(name = "surge_multiplier", nullable = false, precision = 2, scale = 1)
    private BigDecimal surgeMultiplier;

    @Column(nullable = false)
    private Long fare;

    @Column(name = "route_id", length = 64)
    private String routeId;

    @Enumerated(EnumType.STRING)
    @Column(name = "vehicle_type", length = 16)
    private VehicleType vehicleType;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    private RideStatus status;

    @Column(name = "search_radius_km", nullable = false)
    private Short searchRadiusKm;

    @Column(name = "cancel_reason", length = 50)
    private String cancelReason;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    @Column(name = "accepted_at")
    private Instant acceptedAt;

    @Column(name = "arrived_at")
    private Instant arrivedAt;

    @Column(name = "started_at")
    private Instant startedAt;

    @Column(name = "completed_at")
    private Instant completedAt;

    @Column(name = "cancelled_at")
    private Instant cancelledAt;

    public Ride(User passenger, double pickupLat, double pickupLng, String pickupAddress,
                double dropoffLat, double dropoffLng, String dropoffAddress,
                BigDecimal distanceKm, BigDecimal surgeMultiplier, long fare) {
        this.passenger = passenger;
        this.pickupLat = pickupLat;
        this.pickupLng = pickupLng;
        this.pickupAddress = pickupAddress;
        this.dropoffLat = dropoffLat;
        this.dropoffLng = dropoffLng;
        this.dropoffAddress = dropoffAddress;
        this.distanceKm = distanceKm;
        this.surgeMultiplier = surgeMultiplier;
        this.fare = fare;
        this.status = RideStatus.SEARCHING;
        this.searchRadiusKm = 3;
    }

    @PrePersist
    void onCreate() {
        Instant now = Instant.now();
        createdAt = now;
        updatedAt = now;
        if (status == null) {
            status = RideStatus.SEARCHING;
        }
        if (searchRadiusKm == null) {
            searchRadiusKm = 3;
        }
    }

    @PreUpdate
    void onUpdate() {
        updatedAt = Instant.now();
    }
}
