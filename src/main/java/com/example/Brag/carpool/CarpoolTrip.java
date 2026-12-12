package com.example.Brag.carpool;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.PrePersist;
import jakarta.persistence.PreUpdate;
import jakarta.persistence.Table;
import java.time.Instant;

@Entity
@Table(name = "carpool_trips")
public class CarpoolTrip {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "driver_id", nullable = false)
    private Long driverId;

    @Column(name = "origin_text", nullable = false, length = 255)
    private String originText;

    @Column(name = "origin_lat", nullable = false)
    private Double originLat;

    @Column(name = "origin_lng", nullable = false)
    private Double originLng;

    @Column(name = "destination_text", nullable = false, length = 255)
    private String destinationText;

    @Column(name = "dest_lat", nullable = false)
    private Double destinationLat;

    @Column(name = "dest_lng", nullable = false)
    private Double destinationLng;

    @Column(name = "departure_time", nullable = false)
    private Instant departureTime;

    @Column(name = "total_seats", nullable = false)
    private Short totalSeats;

    @Column(name = "available_seats", nullable = false)
    private Short availableSeats;

    @Column(name = "price_per_seat", nullable = false)
    private Long pricePerSeat;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20)
    private CarpoolTripStatus status;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    @Column(name = "started_at")
    private Instant startedAt;

    @Column(name = "completed_at")
    private Instant completedAt;

    @Column(name = "cancelled_at")
    private Instant cancelledAt;

    protected CarpoolTrip() {
        // Required by JPA.
    }

    public CarpoolTrip(long driverId, String originText, double originLat, double originLng,
                       String destinationText, double destinationLat, double destinationLng,
                       Instant departureTime, short totalSeats, long pricePerSeat) {
        this.driverId = driverId;
        this.originText = originText;
        this.originLat = originLat;
        this.originLng = originLng;
        this.destinationText = destinationText;
        this.destinationLat = destinationLat;
        this.destinationLng = destinationLng;
        this.departureTime = departureTime;
        this.totalSeats = totalSeats;
        this.availableSeats = totalSeats;
        this.pricePerSeat = pricePerSeat;
        this.status = CarpoolTripStatus.OPEN;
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

    public Long getDriverId() {
        return driverId;
    }

    public String getOriginText() {
        return originText;
    }

    public Double getOriginLat() {
        return originLat;
    }

    public Double getOriginLng() {
        return originLng;
    }

    public String getDestinationText() {
        return destinationText;
    }

    public Double getDestinationLat() {
        return destinationLat;
    }

    public Double getDestinationLng() {
        return destinationLng;
    }

    public Instant getDepartureTime() {
        return departureTime;
    }

    public Short getTotalSeats() {
        return totalSeats;
    }

    public Short getAvailableSeats() {
        return availableSeats;
    }

    void reserveSeats(int seats) {
        availableSeats = (short) (availableSeats - seats);
        if (availableSeats == 0) {
            status = CarpoolTripStatus.FULL;
        }
    }

    void start(Instant now) {
        status = CarpoolTripStatus.IN_PROGRESS;
        startedAt = now;
    }

    void complete(Instant now) {
        status = CarpoolTripStatus.COMPLETED;
        completedAt = now;
    }

    public Long getPricePerSeat() {
        return pricePerSeat;
    }

    public CarpoolTripStatus getStatus() {
        return status;
    }

    public Instant getCreatedAt() {
        return createdAt;
    }

    public Instant getUpdatedAt() {
        return updatedAt;
    }

    public Instant getStartedAt() {
        return startedAt;
    }

    public Instant getCompletedAt() {
        return completedAt;
    }

    public Instant getCancelledAt() {
        return cancelledAt;
    }
}
