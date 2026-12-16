package com.example.Brag.ride;

import com.example.Brag.common.realtime.StompEnvelope;
import com.example.Brag.dispatch.RideStatus;
import com.example.Brag.ride.dto.RideResponse;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.stereotype.Component;
import org.springframework.transaction.event.TransactionalEventListener;

/** Private ride updates for the passenger and the assigned driver (STOMP contract 4.3). */
@Component
public class RideUpdatePublisher {
    private static final Logger log = LoggerFactory.getLogger(RideUpdatePublisher.class);
    private final SimpMessagingTemplate messaging;

    public RideUpdatePublisher(SimpMessagingTemplate messaging) {
        this.messaging = messaging;
    }

    public record Update(Long rideId, RideStatus previousStatus, RideStatus status,
                         String reason, RideResponse ride) { }

    @TransactionalEventListener
    public void onRideChanged(RideStatusChangedEvent event) {
        String reason = switch (event.status()) {
            case CANCELLED -> RideStatusChangedEvent.NO_DRIVER.equals(event.cancelReason())
                    ? "NO_DRIVER" : "PASSENGER_CANCELLED";
            case DISPATCHING -> event.previousStatus() == RideStatus.DISPATCHING ? "RADIUS_EXPANDED" : null;
            default -> null;
        };
        var message = StompEnvelope.of("RIDE_STATUS_CHANGED", new Update(
                event.rideId(), event.previousStatus(), event.status(), reason, event.ride()));
        send(event.passengerId(), message);
        if (event.driverId() != null) {
            send(event.driverId(), message);
        }
    }

    private void send(Long userId, StompEnvelope<Update> message) {
        try {
            messaging.convertAndSendToUser(userId.toString(), "/queue/ride-updates", message);
        } catch (RuntimeException e) {
            log.warn("Failed to send STOMP update for ride {} to user {}", message.payload().rideId(), userId, e);
        }
    }
}
