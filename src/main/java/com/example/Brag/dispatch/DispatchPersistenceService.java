package com.example.Brag.dispatch;

import com.example.Brag.ride.Ride;
import com.example.Brag.ride.RideRepository;
import com.example.Brag.ride.RideStatusChangedEvent;
import com.example.Brag.ride.dto.RideResponse;
import java.time.Clock;
import java.time.Instant;
import java.util.Objects;
import java.util.Optional;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

/** Transaction boundary for persisted offers and the ride state changed by Cascade Dispatch. */
@Service
public class DispatchPersistenceService {

    private final RideRepository rideRepository;
    private final RideDispatchAttemptRepository attemptRepository;
    private final Clock clock;
    private final ApplicationEventPublisher events;

    public DispatchPersistenceService(RideRepository rideRepository,
                                      RideDispatchAttemptRepository attemptRepository,
                                      Clock clock,
                                      ApplicationEventPublisher events) {
        this.rideRepository = rideRepository;
        this.attemptRepository = attemptRepository;
        this.clock = clock;
        this.events = events;
    }

    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public Optional<RideDispatchAttempt> createOffer(Long rideId, Long driverId, int radiusKm,
                                                      double distanceKm, double score,
                                                      Instant offeredAt, Instant expiresAt) {
        Optional<Ride> rideResult = rideRepository.findByIdForUpdate(rideId);
        if (rideResult.isEmpty()) {
            return Optional.empty();
        }

        Ride ride = rideResult.get();
        RideStatus previous = ride.getStatus();
        if (previous == RideStatus.SEARCHING) {
            ride.setStatus(RideStateMachine.next(ride.getStatus(), RideAction.DISPATCH));
        } else if (ride.getStatus() != RideStatus.DISPATCHING) {
            return Optional.empty();
        }
        boolean changed = previous == RideStatus.SEARCHING
                || !Objects.equals(ride.getSearchRadiusKm(), (short) radiusKm);
        ride.setSearchRadiusKm((short) radiusKm);
        if (changed) {
            events.publishEvent(new RideStatusChangedEvent(previous, RideResponse.from(ride, null)));
        }

        return Optional.of(attemptRepository.save(new RideDispatchAttempt(
                rideId, driverId, radiusKm, distanceKm, score, offeredAt, expiresAt)));
    }

    /** Marks a still-active offer as timed out; the caller advances the in-memory queue on success. */
    @Transactional
    public boolean expireOffer(Long rideId, Long driverId, Long expectedOfferId) {
        Optional<Ride> rideResult = rideRepository.findByIdForUpdate(rideId);
        if (rideResult.isEmpty() || rideResult.get().getStatus() != RideStatus.DISPATCHING) {
            return false;
        }

        Optional<RideDispatchAttempt> attemptResult = attemptRepository.findForUpdate(
                rideId, driverId, DispatchAttemptResult.PENDING);
        if (attemptResult.isEmpty()) {
            return false;
        }

        RideDispatchAttempt attempt = attemptResult.get();
        if (!attempt.getId().equals(expectedOfferId) || attempt.getExpiresAt().isAfter(Instant.now(clock))) {
            return false;
        }
        attempt.setResult(DispatchAttemptResult.TIMEOUT);
        attempt.setRespondedAt(Instant.now(clock));
        return true;
    }

    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void cancelPendingOffers(Long rideId) {
        attemptRepository.cancelPending(rideId, DispatchAttemptResult.PENDING, DispatchAttemptResult.CANCELLED);
    }

    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void cancelRideWithoutDrivers(Long rideId) {
        rideRepository.findByIdForUpdate(rideId).ifPresent(ride -> {
            if (ride.getStatus() == RideStatus.SEARCHING || ride.getStatus() == RideStatus.DISPATCHING) {
                RideStatus previous = ride.getStatus();
                ride.setStatus(RideStateMachine.next(previous, RideAction.NO_DRIVER));
                ride.setCancelledAt(Instant.now(clock));
                attemptRepository.cancelPending(rideId,
                        DispatchAttemptResult.PENDING, DispatchAttemptResult.CANCELLED);
                events.publishEvent(new RideStatusChangedEvent(previous, RideResponse.from(ride, null),
                        RideStatusChangedEvent.NO_DRIVER));
            }
        });
    }
}
