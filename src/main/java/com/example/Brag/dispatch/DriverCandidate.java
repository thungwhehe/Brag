package com.example.Brag.dispatch;

import java.util.Objects;

/** Candidate score: distance in km plus a penalty of 2 km times the seven-day rejection rate. */
public class DriverCandidate implements Comparable<DriverCandidate> {

    private final Long driverId;
    private final double distanceKm;
    private final double rejectionRate;
    private final double score;

    public DriverCandidate(
            Long driverId,
            double distanceKm,
            double rejectionRate) {

        this.driverId = Objects.requireNonNull(driverId, "Driver ID cannot be null");

        if (!Double.isFinite(distanceKm) || distanceKm < 0) {
            throw new IllegalArgumentException("Invalid distance");
        }

        if (!Double.isFinite(rejectionRate)
                || rejectionRate < 0
                || rejectionRate > 1) {
            throw new IllegalArgumentException("Invalid rejection rate");
        }

        this.distanceKm = distanceKm;
        this.rejectionRate = rejectionRate;
        this.score = distanceKm + 2.0 * rejectionRate;
    }

    public Long getDriverId() {
        return driverId;
    }

    public double getDistanceKm() {
        return distanceKm;
    }

    public double getRejectionRate() {
        return rejectionRate;
    }

    public double getScore() {
        return score;
    }

    @Override
    public int compareTo(DriverCandidate other) {
        int byScore = Double.compare(this.score, other.score);
        return byScore != 0 ? byScore : this.driverId.compareTo(other.driverId);
    }
}
