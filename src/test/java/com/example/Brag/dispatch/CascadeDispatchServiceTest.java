package com.example.Brag.dispatch;

import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.DriverProfileRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.scheduling.TaskScheduler;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneId;
import java.util.List;
import java.util.concurrent.ScheduledFuture;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.doReturn;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class CascadeDispatchServiceTest {

    private static final Instant NOW = Instant.parse("2026-11-05T10:00:00Z");
    private static final double PICKUP_LAT = 0.0;
    private static final double PICKUP_LNG = 0.0;

    @Mock
    private DriverProfileRepository driverRepository;

    @Mock
    private DriverRejectionRateRepository rejectionRateRepository;

    @Mock
    private SimpMessagingTemplate messagingTemplate;

    @Mock
    private TaskScheduler taskScheduler;

    private CascadeDispatchService dispatchService;

    @BeforeEach
    void setUp() {
        Clock fixedClock = Clock.fixed(NOW, ZoneId.of("UTC"));
        dispatchService = new CascadeDispatchService(
                driverRepository,
                rejectionRateRepository,
                messagingTemplate,
                taskScheduler,
                fixedClock
        );
    }

    @Test
    void invitesCandidateWithLowestDistanceAndRejectionScore() {
        DriverProfile nearbyHighRejection = driverAtDistance(1L, 0.1);
        DriverProfile fartherLowRejection = driverAtDistance(2L, 0.5);
        when(driverRepository.findAvailableDrivers())
                .thenReturn(List.of(nearbyHighRejection, fartherLowRejection));
        when(rejectionRateRepository.findSevenDayRejectionRate(1L)).thenReturn(0.25);
        when(rejectionRateRepository.findSevenDayRejectionRate(2L)).thenReturn(0.0);

        dispatchService.startDispatch(100L, PICKUP_LAT, PICKUP_LNG);

        verifyOfferSentTo(2L);
    }

    @Test
    void sendsOfferWithFifteenSecondServerExpiry() {
        when(driverRepository.findAvailableDrivers()).thenReturn(List.of(driverAtDistance(1L, 0.1)));
        ArgumentCaptor<CascadeDispatchService.RideOfferPayload> payloadCaptor =
                ArgumentCaptor.forClass(CascadeDispatchService.RideOfferPayload.class);

        dispatchService.startDispatch(100L, PICKUP_LAT, PICKUP_LNG);

        verify(messagingTemplate).convertAndSendToUser(
                eq("1"), eq("/queue/ride-offers"), payloadCaptor.capture());
        assertThat(payloadCaptor.getValue().rideId()).isEqualTo(100L);
        assertThat(payloadCaptor.getValue().type()).isEqualTo("RIDE_OFFER");
        assertThat(payloadCaptor.getValue().expiresAtEpoch()).isEqualTo(NOW.plusSeconds(15).toEpochMilli());

        ArgumentCaptor<Instant> expiryCaptor = ArgumentCaptor.forClass(Instant.class);
        verify(taskScheduler).schedule(any(Runnable.class), expiryCaptor.capture());
        assertThat(expiryCaptor.getValue()).isEqualTo(NOW.plusSeconds(15));
    }

    @Test
    void rejectionInvitesNextCandidateAndStaleTimeoutDoesNotSkipAnotherDriver() {
        when(driverRepository.findAvailableDrivers()).thenReturn(List.of(
                driverAtDistance(1L, 0.1), driverAtDistance(2L, 0.2), driverAtDistance(3L, 0.3)));
        ArgumentCaptor<Runnable> timeoutCaptor = ArgumentCaptor.forClass(Runnable.class);

        dispatchService.startDispatch(100L, PICKUP_LAT, PICKUP_LNG);
        verify(taskScheduler).schedule(timeoutCaptor.capture(), any(Instant.class));

        dispatchService.handleDriverRejectionOrTimeout(100L, 1L);
        timeoutCaptor.getValue().run(); // late timeout for driver 1 must not advance past driver 2

        verifyOfferSentTo(1L);
        verifyOfferSentTo(2L);
        verify(messagingTemplate, never()).convertAndSendToUser(
                eq("3"), eq("/queue/ride-offers"), any());
        verify(taskScheduler, times(2)).schedule(any(Runnable.class), any(Instant.class));
    }

    @Test
    void timeoutInvitesNextCandidate() {
        when(driverRepository.findAvailableDrivers()).thenReturn(List.of(
                driverAtDistance(1L, 0.1), driverAtDistance(2L, 0.2)));
        ArgumentCaptor<Runnable> timeoutCaptor = ArgumentCaptor.forClass(Runnable.class);

        dispatchService.startDispatch(100L, PICKUP_LAT, PICKUP_LNG);
        verify(taskScheduler).schedule(timeoutCaptor.capture(), any(Instant.class));
        timeoutCaptor.getValue().run();

        verifyOfferSentTo(2L);
        verify(taskScheduler, times(2)).schedule(any(Runnable.class), any(Instant.class));
    }

    @Test
    void expandsRadiusFromThreeToFiveToSevenAndStopsAfterLastTimeout() {
        when(driverRepository.findAvailableDrivers()).thenReturn(List.of(
                driverAtDistance(4L, 4.0), driverAtDistance(6L, 6.0)));
        ArgumentCaptor<Runnable> firstTimeoutCaptor = ArgumentCaptor.forClass(Runnable.class);

        dispatchService.startDispatch(100L, PICKUP_LAT, PICKUP_LNG);
        verify(taskScheduler).schedule(firstTimeoutCaptor.capture(), any(Instant.class));
        verifyOfferSentTo(4L); // eligible after expanding to 5 km

        firstTimeoutCaptor.getValue().run();
        ArgumentCaptor<Runnable> timeoutsCaptor = ArgumentCaptor.forClass(Runnable.class);
        verify(taskScheduler, times(2)).schedule(timeoutsCaptor.capture(), any(Instant.class));
        verifyOfferSentTo(6L); // eligible after expanding to 7 km

        timeoutsCaptor.getAllValues().get(1).run();
        verify(driverRepository, times(5)).findAvailableDrivers();
        verify(messagingTemplate, times(2)).convertAndSendToUser(
                any(String.class), eq("/queue/ride-offers"), any());
    }

    @Test
    void noCandidatesAtAnyRadiusEndsWithoutSendingOffers() {
        when(driverRepository.findAvailableDrivers()).thenReturn(List.of());

        dispatchService.startDispatch(100L, PICKUP_LAT, PICKUP_LNG);

        verify(driverRepository, times(3)).findAvailableDrivers(); // 3 km, 5 km, 7 km
        verifyNoOffersSent();
    }

    @Test
    void acceptanceCancelsTimeoutAndMakesLateTimeoutHarmless() {
        when(driverRepository.findAvailableDrivers()).thenReturn(List.of(driverAtDistance(1L, 0.1)));
        ScheduledFuture<?> timeout = mock(ScheduledFuture.class);
        doReturn(timeout).when(taskScheduler).schedule(any(Runnable.class), any(Instant.class));
        ArgumentCaptor<Runnable> timeoutCaptor = ArgumentCaptor.forClass(Runnable.class);

        dispatchService.startDispatch(100L, PICKUP_LAT, PICKUP_LNG);
        verify(taskScheduler).schedule(timeoutCaptor.capture(), any(Instant.class));
        dispatchService.handleDriverAcceptance(100L, 1L);
        timeoutCaptor.getValue().run();

        verify(timeout).cancel(false);
        verify(driverRepository, times(1)).findAvailableDrivers();
        verify(messagingTemplate, times(1)).convertAndSendToUser(
                any(String.class), eq("/queue/ride-offers"), any());
    }

    @Test
    void repeatedStartDoesNotReplaceAnActiveDispatch() {
        when(driverRepository.findAvailableDrivers()).thenReturn(List.of(driverAtDistance(1L, 0.1)));

        dispatchService.startDispatch(100L, PICKUP_LAT, PICKUP_LNG);
        dispatchService.startDispatch(100L, PICKUP_LAT, PICKUP_LNG);

        verify(driverRepository, times(1)).findAvailableDrivers();
        verify(messagingTemplate, times(1)).convertAndSendToUser(
                any(String.class), eq("/queue/ride-offers"), any());
    }

    private DriverProfile driverAtDistance(Long driverId, double distanceKm) {
        DriverProfile driver = new DriverProfile();
        driver.setUserId(driverId);
        driver.setLat(PICKUP_LAT + distanceKm / 111.195);
        driver.setLng(PICKUP_LNG);
        return driver;
    }

    private void verifyOfferSentTo(Long driverId) {
        verify(messagingTemplate).convertAndSendToUser(
                eq(driverId.toString()), eq("/queue/ride-offers"), any());
    }

    private void verifyNoOffersSent() {
        verify(messagingTemplate, never()).convertAndSendToUser(
                any(String.class), any(String.class), any());
    }
}
