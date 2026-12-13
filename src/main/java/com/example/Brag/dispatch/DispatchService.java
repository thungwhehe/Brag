package com.example.Brag.dispatch;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.error.ErrorCodes;
import com.example.Brag.ride.Ride;
import com.example.Brag.ride.RideRepository;
import com.example.Brag.ride.RideStatusChangedEvent;
import com.example.Brag.ride.dto.RideResponse;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.DriverProfileRepository;
import java.time.Clock;
import java.time.Instant;
import java.util.Optional;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** Accept and reject operations for the active Cascade Dispatch offer (TV2). */
@Service
public class DispatchService {

    private final RideRepository rideRepository;
    private final RideDispatchAttemptRepository attemptRepository;
    private final DriverProfileRepository driverProfileRepository;
    private final CascadeDispatchService cascadeDispatchService;
    private final DispatchOfferQueryRepository offerQueryRepository;
    private final Clock clock;
    private final ApplicationEventPublisher events;

    public DispatchService(RideRepository rideRepository,
                           RideDispatchAttemptRepository attemptRepository,
                           DriverProfileRepository driverProfileRepository,
                           CascadeDispatchService cascadeDispatchService,
                           DispatchOfferQueryRepository offerQueryRepository,
                           Clock clock,
                           ApplicationEventPublisher events) {
        this.rideRepository = rideRepository;
        this.attemptRepository = attemptRepository;
        this.driverProfileRepository = driverProfileRepository;
        this.cascadeDispatchService = cascadeDispatchService;
        this.offerQueryRepository = offerQueryRepository;
        this.clock = clock;
        this.events = events;
    }

    /** FR-10: fetch the driver's unexpired pending offer after reconnecting. */
    @Transactional(readOnly = true)
    public Optional<CurrentOfferResponse> getCurrentOffer(Long driverId) {
        return offerQueryRepository.findCurrentForDriver(driverId, Instant.now(clock));
    }

    /** FR-11/NFR-02: atomically accept the active offer and reserve this driver. */
    @Transactional
    public RideResponse acceptRide(Long driverId, Long rideId) {
        Ride ride = rideRepository.findByIdForUpdate(rideId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy chuyến"));
        if (ride.getStatus() != RideStatus.DISPATCHING) {
            throw offerNotActive();
        }

        RideDispatchAttempt attempt = attemptRepository.findForUpdate(
                        rideId, driverId, DispatchAttemptResult.PENDING)
                .orElseThrow(DispatchService::offerNotActive);
        Instant now = Instant.now(clock);
        if (!attempt.getExpiresAt().isAfter(now)) {
            throw offerNotActive();
        }

        DriverProfile profile = driverProfileRepository.findByIdForUpdate(driverId)
                .orElseThrow(() -> ApiException.forbidden("Tài xế không hợp lệ"));
        if (!profile.isApproved() || !profile.getUser().isActive()) {
            throw ApiException.forbidden("Tài khoản tài xế chưa được phép nhận chuyến");
        }
        if (profile.getCurrentRideId() != null || driverProfileRepository.hasActiveRide(driverId)) {
            throw ApiException.conflict(ErrorCodes.USER_HAS_ACTIVE_RIDE,
                    "Tài xế đang có một chuyến chưa kết thúc");
        }

        ride.setStatus(RideStateMachine.next(ride.getStatus(), RideAction.ACCEPT));
        ride.setDriver(profile.getUser());
        ride.setAcceptedAt(now);
        profile.setCurrentRideId(rideId);
        attempt.setResult(DispatchAttemptResult.ACCEPTED);
        attempt.setRespondedAt(now);

        RideResponse response = RideResponse.from(ride, profile);
        events.publishEvent(new RideStatusChangedEvent(RideStatus.DISPATCHING, response));

        afterCommit(() -> cascadeDispatchService.handleDriverAcceptance(rideId, driverId));
        return response;
    }

    /** FR-11/FR-17: reject a live offer and advance Cascade after the transaction commits. */
    @Transactional
    public void rejectRide(Long driverId, Long rideId) {
        Ride ride = rideRepository.findByIdForUpdate(rideId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy chuyến"));
        if (ride.getStatus() != RideStatus.DISPATCHING) {
            throw offerNotActive();
        }

        RideDispatchAttempt attempt = attemptRepository.findForUpdate(
                        rideId, driverId, DispatchAttemptResult.PENDING)
                .orElseThrow(DispatchService::offerNotActive);
        Instant now = Instant.now(clock);
        if (!attempt.getExpiresAt().isAfter(now)) {
            throw offerNotActive();
        }

        attempt.setResult(DispatchAttemptResult.REJECTED);
        attempt.setRespondedAt(now);
        afterCommit(() -> cascadeDispatchService.handleDriverRejectionOrTimeout(rideId, driverId));
    }

    private static ApiException offerNotActive() {
        return ApiException.conflict(ErrorCodes.OFFER_NOT_ACTIVE,
                "Lời mời đã hết hạn hoặc không còn dành cho bạn");
    }

    private static void afterCommit(Runnable action) {
        if (org.springframework.transaction.support.TransactionSynchronizationManager.isSynchronizationActive()) {
            org.springframework.transaction.support.TransactionSynchronizationManager
                    .registerSynchronization(new org.springframework.transaction.support.TransactionSynchronization() {
                        @Override
                        public void afterCommit() {
                            action.run();
                        }
                    });
        } else {
            action.run();
        }
    }
}
