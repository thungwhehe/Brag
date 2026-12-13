package com.example.Brag.ride;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.AdditionalAnswers.returnsFirstArg;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoMoreInteractions;
import static org.mockito.Mockito.when;

import com.example.Brag.common.realtime.StompEnvelope;
import com.example.Brag.dispatch.DispatchPersistenceService;
import com.example.Brag.dispatch.RideDispatchAttemptRepository;
import com.example.Brag.dispatch.RideStatus;
import com.example.Brag.ride.dto.RideResponse;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import java.math.BigDecimal;
import java.time.Clock;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Optional;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.messaging.simp.SimpMessagingTemplate;

class RideUpdatePublisherTest {
    private final SimpMessagingTemplate messaging = mock(SimpMessagingTemplate.class);
    private final RideUpdatePublisher publisher = new RideUpdatePublisher(messaging);

    private static Ride ride() {
        User passenger = new User("guest@example.com", "hash", "Khách", "0900000002", Role.PASSENGER);
        passenger.setId(2L);
        Ride ride = new Ride(passenger, 21, 105, "A", 21.01, 105, "B", BigDecimal.ONE, BigDecimal.ONE, 21000);
        ride.setId(41L);
        return ride;
    }

    @Test
    void dispatchPublishesOnlyOnFirstOfferAndRadiusChange() {
        var rides = mock(RideRepository.class);
        when(rides.findByIdForUpdate(41L)).thenReturn(Optional.of(ride()));
        var attempts = mock(RideDispatchAttemptRepository.class);
        when(attempts.save(any())).thenAnswer(returnsFirstArg());
        var events = new ArrayList<Object>();
        var dispatch = new DispatchPersistenceService(rides, attempts, Clock.systemUTC(), events::add);
        var time = Instant.now();
        for (int radius : new int[] {3, 3, 5}) {
            dispatch.createOffer(41L, 5L, radius, 1, 1, time, time.plusSeconds(15));
        }
        assertThat(events).hasSize(2);
        var first = (RideStatusChangedEvent) events.getFirst();
        assertThat(first.previousStatus()).isEqualTo(RideStatus.SEARCHING);
        assertThat(first.ride().searchRadiusKm()).isEqualTo(3);
        publisher.onRideChanged((RideStatusChangedEvent) events.getLast());
        var message = passengerMessage();
        assertThat(message.payload().reason()).isEqualTo("RADIUS_EXPANDED");
        assertThat(message.payload().ride().searchRadiusKm()).isEqualTo(5);
        verifyNoMoreInteractions(messaging);
    }

    @Test
    void cancellationSharesOneSnapshotWithBothParties() {
        Ride ride = ride();
        User driver = new User("driver@example.com", "hash", "Tài xế", "0910000005", Role.DRIVER);
        driver.setId(5L);
        ride.setDriver(driver);
        ride.setStatus(RideStatus.CANCELLED);
        ride.setCancelReason("WAIT_TOO_LONG");
        var snapshot = RideResponse.from(ride, null);
        publisher.onRideChanged(new RideStatusChangedEvent(RideStatus.ACCEPTED, snapshot));
        var message = passengerMessage();
        assertThat(message.payload()).isEqualTo(new RideUpdatePublisher.Update(
                41L, RideStatus.ACCEPTED, RideStatus.CANCELLED, "PASSENGER_CANCELLED", snapshot));
        verify(messaging).convertAndSendToUser("5", "/queue/ride-updates", message);
        verifyNoMoreInteractions(messaging);
    }

    @Test
    void noDriverOnlyReachesPassenger() {
        Ride ride = ride();
        ride.setStatus(RideStatus.CANCELLED);
        publisher.onRideChanged(new RideStatusChangedEvent(RideStatus.SEARCHING, RideResponse.from(ride, null),
                RideStatusChangedEvent.NO_DRIVER));
        assertThat(passengerMessage().payload().reason()).isEqualTo("NO_DRIVER");
        verifyNoMoreInteractions(messaging);
    }

    private StompEnvelope<RideUpdatePublisher.Update> passengerMessage() {
        ArgumentCaptor<StompEnvelope<RideUpdatePublisher.Update>> captor = ArgumentCaptor.captor();
        verify(messaging).convertAndSendToUser(eq("2"), eq("/queue/ride-updates"), captor.capture());
        var message = captor.getValue();
        assertThat(message.type()).isEqualTo("RIDE_STATUS_CHANGED");
        assertThat(message.version()).isOne();
        assertThat(message.id()).isNotBlank();
        assertThat(message.sentAt()).isNotNull();
        return message;
    }
}
