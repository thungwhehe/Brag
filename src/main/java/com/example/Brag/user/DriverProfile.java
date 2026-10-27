package com.example.Brag.user;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.FetchType;
import jakarta.persistence.Id;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.MapsId;
import jakarta.persistence.OneToOne;
import jakarta.persistence.PrePersist;
import jakarta.persistence.PreUpdate;
import jakarta.persistence.Table;
import java.time.Instant;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

/**
 * Bảng driver_profiles, khóa chính trùng users.id.
 *
 * <p>current_ride_id để kiểu Long thay vì quan hệ tới Ride, để module user không phụ thuộc module ride.
 * Ràng buộc DB: chưa duyệt thì không được online (ck_driver_online_requires_approval).
 */
@Entity
@Table(name = "driver_profiles")
@Getter
@Setter
@NoArgsConstructor
public class DriverProfile {

    @Id
    @Column(name = "user_id")
    private Long userId;

    @MapsId
    @OneToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "user_id")
    private User user;

    @Column(name = "vehicle_plate", nullable = false, length = 20)
    private String vehiclePlate;

    @Enumerated(EnumType.STRING)
    @Column(name = "vehicle_type", nullable = false, length = 20)
    private VehicleType vehicleType;

    @Column(name = "is_approved", nullable = false)
    private boolean approved;

    @Column(name = "is_online", nullable = false)
    private boolean online;

    private Double lat;

    private Double lng;

    @Column(name = "location_updated_at")
    private Instant locationUpdatedAt;

    @Column(name = "current_ride_id")
    private Long currentRideId;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    public DriverProfile(User user, String vehiclePlate, VehicleType vehicleType) {
        this.user = user;
        this.vehiclePlate = vehiclePlate;
        this.vehicleType = vehicleType;
    }

    @PrePersist
    void onCreate() {
        Instant now = Instant.now();
        createdAt = now;
        updatedAt = now;
    }

    @PreUpdate
    void onUpdate() {
        updatedAt = Instant.now();
    }
}
