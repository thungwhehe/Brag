package com.example.Brag.carpool;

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
import java.time.Instant;

@Entity
@Table(name = "carpool_bookings")
public class CarpoolBooking {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(fetch = FetchType.LAZY, optional = false)
    @JoinColumn(name = "trip_id", nullable = false)
    private CarpoolTrip trip;

    @Column(name = "passenger_id", nullable = false)
    private Long passengerId;

    @Column(nullable = false)
    private Short seats;

    @Column(name = "pickup_text", nullable = false, length = 255)
    private String pickupText;

    @Column(name = "pickup_lat", nullable = false)
    private Double pickupLat;

    @Column(name = "pickup_lng", nullable = false)
    private Double pickupLng;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    private CarpoolBookingStatus status;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    @Column(name = "picked_up_at")
    private Instant pickedUpAt;

    @Column(name = "cancelled_at")
    private Instant cancelledAt;

    protected CarpoolBooking() {
        // Required by JPA.
    }

    public CarpoolBooking(CarpoolTrip trip, long passengerId, short seats,
                          String pickupText, double pickupLat, double pickupLng) {
        this.trip = trip;
        this.passengerId = passengerId;
        this.seats = seats;
        this.pickupText = pickupText;
        this.pickupLat = pickupLat;
        this.pickupLng = pickupLng;
        this.status = CarpoolBookingStatus.CONFIRMED;
    }

    @PrePersist
    void setCreationTimestamps() {
        Instant now = Instant.now();
        if (createdAt == null) {
            createdAt = now;
        }
        updatedAt = now;
    }

    @PreUpdate
    void setUpdateTimestamp() {
        updatedAt = Instant.now();
    }

    public Long getId() {
        return id;
    }

    public CarpoolTrip getTrip() {
        return trip;
    }

    public Long getTripId() {
        return trip == null ? null : trip.getId();
    }

    public Long getPassengerId() {
        return passengerId;
    }

    public Short getSeats() {
        return seats;
    }

    public String getPickupText() {
        return pickupText;
    }

    public Double getPickupLat() {
        return pickupLat;
    }

    public Double getPickupLng() {
        return pickupLng;
    }

    public CarpoolBookingStatus getStatus() {
        return status;
    }

    public Instant getCreatedAt() {
        return createdAt;
    }

    public Instant getUpdatedAt() {
        return updatedAt;
    }

    public Instant getPickedUpAt() {
        return pickedUpAt;
    }

    void pickUp(Instant now) {
        status = CarpoolBookingStatus.PICKED_UP;
        pickedUpAt = now;
    }

    public Instant getCancelledAt() {
        return cancelledAt;
    }
}
