package com.example.Brag.dispatch;

import com.example.Brag.common.GeoUtils;
import com.example.Brag.ride.GoongRoads;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.DriverProfileRepository;
import com.example.Brag.user.VehicleType;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.scheduling.TaskScheduler;
import org.springframework.stereotype.Service;

import java.time.Clock;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ScheduledFuture;

@Service
public class CascadeDispatchService {

    private static final Logger log = LoggerFactory.getLogger(CascadeDispatchService.class);

    private final GoongRoads roads;
    private final DriverProfileRepository driverRepository;
    private final DriverRejectionRateRepository rejectionRateRepository;
    private final SimpMessagingTemplate messagingTemplate;
    private final TaskScheduler taskScheduler;
    private final Clock clock;
    private final DispatchPersistenceService dispatchPersistenceService;
    private final DispatchOfferQueryRepository offerQueryRepository;

    private final ConcurrentHashMap<Long, DispatchContext> activeDispatches = new ConcurrentHashMap<>();

    public record RideOfferEvent(String type, int version, String id, Instant sentAt,
                                 CurrentOfferResponse payload) {}

    public record OfferClosedPayload(Long offerId, Long rideId, String reason) {}

    public record OfferClosedEvent(String type, int version, String id, Instant sentAt,
                                   OfferClosedPayload payload) {}

    public CascadeDispatchService(
            DriverProfileRepository driverRepository,
            DriverRejectionRateRepository rejectionRateRepository,
            SimpMessagingTemplate messagingTemplate,
            TaskScheduler taskScheduler,
            Clock clock,
            DispatchPersistenceService dispatchPersistenceService,
            DispatchOfferQueryRepository offerQueryRepository) {
        this(driverRepository, rejectionRateRepository, messagingTemplate, taskScheduler, clock,
                dispatchPersistenceService, offerQueryRepository, new GoongRoads(""));
    }

    @Autowired
    public CascadeDispatchService(DriverProfileRepository driverRepository,
            DriverRejectionRateRepository rejectionRateRepository, SimpMessagingTemplate messagingTemplate,
            TaskScheduler taskScheduler, Clock clock, DispatchPersistenceService dispatchPersistenceService,
            DispatchOfferQueryRepository offerQueryRepository, GoongRoads roads) {
        this.roads = roads;
        this.driverRepository = driverRepository;
        this.rejectionRateRepository = rejectionRateRepository;
        this.messagingTemplate = messagingTemplate;
        this.taskScheduler = taskScheduler;
        this.clock = clock;
        this.dispatchPersistenceService = dispatchPersistenceService;
        this.offerQueryRepository = offerQueryRepository;
    }

    public void startDispatch(Long rideId, double pickupLat, double pickupLng) {
        startDispatch(rideId, pickupLat, pickupLng, null);
    }

    public void startDispatch(Long rideId, double pickupLat, double pickupLng, VehicleType vehicle) {
        DispatchContext context = new DispatchContext(pickupLat, pickupLng, vehicle);
        if (activeDispatches.putIfAbsent(rideId, context) == null) {
            advanceSafely(rideId);
        }
    }

    /**
     * Mời ứng viên kế tiếp, không để lỗi thoát ra ngoài. startDispatch chạy ngay sau khi request đặt chuyến
     * commit, còn timeout chạy trên luồng hẹn giờ: lỗi thoát ra sẽ làm request đặt chuyến trả 500 (dù chuyến đã
     * tạo) hoặc làm chuyến kẹt mãi ở SEARCHING/DISPATCHING. Gặp lỗi thì dừng điều phối và hủy chuyến
     * (NO_DRIVER) để hành khách đặt lại được.
     */
    private void advanceSafely(Long rideId) {
        try {
            findAndInviteNextCandidate(rideId);
        } catch (RuntimeException e) {
            log.error("Điều phối chuyến {} lỗi, dừng điều phối và hủy chuyến", rideId, e);
            DispatchContext context = activeDispatches.remove(rideId);
            if (context != null) {
                synchronized (context) {
                    context.cancelTimeout();
                }
            }
            try {
                dispatchPersistenceService.cancelRideWithoutDrivers(rideId);
            } catch (RuntimeException cancelError) {
                log.error("Không hủy được chuyến {} sau lỗi điều phối", rideId, cancelError);
            }
        }
    }

    private void findAndInviteNextCandidate(Long rideId) {
        DispatchContext context = activeDispatches.get(rideId);
        if (context == null) return;

        List<DriverProfile> onlineDrivers = driverRepository.findAvailableDrivers();
        // Tài xế đang giữ lời mời của chuyến khác chưa mời được (mỗi tài xế một lời mời PENDING)
        Set<Long> busyDrivers = offerQueryRepository.findDriverIdsWithPendingOffer();
        List<DriverCandidate> candidates = new ArrayList<>();
        Map<Long, GoongRoads.Origin> positions = new HashMap<>();
        for (DriverProfile driver : onlineDrivers) {
            if (context.vehicle != null && driver.getVehicleType() != context.vehicle) continue;
            if (busyDrivers.contains(driver.getUserId())) {
                continue;
            }
            // Đồng bộ khi đọc trạng thái rejected để đảm bảo dữ liệu nhất quán
            synchronized (context) {
                if (context.getRejectedDriverIds().contains(driver.getUserId())
                        || context.getUnavailableDriverIds().contains(driver.getUserId())) {
                    continue;
                }
            }

            double distanceKm = GeoUtils.haversineKmRaw(
                    context.getPickupLat(), context.getPickupLng(),
                    driver.getLat(), driver.getLng()
            );

            if (distanceKm <= context.getCurrentRadiusKm()) {
                positions.put(driver.getUserId(), new GoongRoads.Origin(driver.getUserId(), driver.getLat(), driver.getLng()));
                double rejectionRate = rejectionRateRepository.findSevenDayRejectionRate(driver.getUserId());
                candidates.add(new DriverCandidate(driver.getUserId(), distanceKm, rejectionRate));
            }
        }

        if (candidates.isEmpty()) {
            handleNoMoreCandidates(rideId);
        } else {
            var nearest = candidates.stream().sorted(Comparator.comparingDouble(DriverCandidate::getDistanceKm)
                    .thenComparing(DriverCandidate::getDriverId)).limit(5).toList();
            var travel = roads.times(nearest.stream().map(c -> positions.get(c.getDriverId())).toList(),
                    context.pickupLat, context.pickupLng, context.vehicle);
            inviteDriver(rideId, best(candidates, travel), context.getCurrentRadiusKm());
        }
    }

    static DriverCandidate best(List<DriverCandidate> candidates, Map<Long, GoongRoads.Travel> travel) {
        // Never mix minutes and straight-line distances in the same ranking.
        return candidates.stream().filter(c -> travel.containsKey(c.getDriverId())).map(c -> {
            var trip = travel.get(c.getDriverId());
            return new DriverCandidate(c.getDriverId(), trip.km(), c.getRejectionRate(), trip.minutes());
        }).min(Comparator.naturalOrder()).orElseGet(() -> Collections.min(candidates));
    }

    private void inviteDriver(Long rideId, DriverCandidate candidate, int radiusKm) {
        DispatchContext context = activeDispatches.get(rideId);
        if (context == null) return;

        Instant offeredAt = Instant.now(clock);
        Instant expiresAt = offeredAt.plusSeconds(15);
        Long driverId = candidate.getDriverId();
        RideDispatchAttempt attempt;
        try {
            attempt = dispatchPersistenceService.createOffer(
                    rideId, driverId, radiusKm, candidate.getDistanceKm(), candidate.getScore(), offeredAt, expiresAt)
                    .orElse(null);
        } catch (DataIntegrityViolationException e) {
            // Chuyến khác vừa mời đúng tài xế này giữa lúc chọn và lúc ghi: bỏ qua tài xế, mời người kế tiếp
            log.info("Tài xế {} vừa nhận lời mời khác, bỏ qua cho chuyến {}", driverId, rideId);
            synchronized (context) {
                context.getUnavailableDriverIds().add(driverId);
            }
            findAndInviteNextCandidate(rideId);
            return;
        }
        if (attempt == null) {
            activeDispatches.remove(rideId, context);
            return;
        }
        CurrentOfferResponse offer = offerQueryRepository.findCurrentForDriver(driverId, offeredAt).orElse(null);
        if (offer == null || !attempt.getId().equals(offer.offerId())) {
            dispatchPersistenceService.cancelPendingOffers(rideId);
            activeDispatches.remove(rideId, context);
            return;
        }

        // Khóa ngữ cảnh trước khi thay đổi trạng thái mời
        synchronized (context) {
            if (activeDispatches.get(rideId) != context) {
                dispatchPersistenceService.cancelPendingOffers(rideId);
                return;
            }
            context.setCurrentDriverId(driverId);
            context.setCurrentOfferId(attempt.getId());

            messagingTemplate.convertAndSendToUser(
                    driverId.toString(),
                    "/queue/ride-offers",
                    new RideOfferEvent("RIDE_OFFER", 1, UUID.randomUUID().toString(),
                            offeredAt, offer)
            );

            ScheduledFuture<?> timeoutTask = taskScheduler.schedule(() -> {
                if (dispatchPersistenceService.expireOffer(rideId, driverId, attempt.getId())) {
                    handleDriverTimeout(rideId, driverId);
                }
            }, expiresAt);

            context.setCurrentTimeoutTask(timeoutTask);
        }
    }

    public void handleDriverRejectionOrTimeout(Long rideId, Long driverId) {
        closeOfferAndFindNext(rideId, driverId, "REJECTED");
    }

    public void handleDriverTimeout(Long rideId, Long driverId) {
        closeOfferAndFindNext(rideId, driverId, "TIMEOUT");
    }

    private void closeOfferAndFindNext(Long rideId, Long driverId, String reason) {
        DispatchContext context = activeDispatches.get(rideId);
        if (context == null) return;

        boolean shouldFindNext = false;
        Long offerId = null;

        // Khóa Monitor: Đảm bảo tác vụ timeout và thao tác ấn nút không dẫm chân lên nhau
        synchronized (context) {
            if (driverId.equals(context.getCurrentDriverId())) {
                offerId = context.getCurrentOfferId();
                context.cancelTimeout();
                context.getRejectedDriverIds().add(driverId);
                context.setCurrentDriverId(null);
                context.setCurrentOfferId(null);
                shouldFindNext = true;
            }
        }

        // Tách lệnh gọi đệ quy ra khỏi block synchronized để tránh deadlock (deadlock-free design)
        if (shouldFindNext) {
            sendOfferClosed(driverId, rideId, offerId, reason);
            advanceSafely(rideId);
        }
    }

    public void handleDriverAcceptance(Long rideId, Long driverId) {
        DispatchContext context = activeDispatches.get(rideId);
        if (context == null) return;

        Long offerId = null;
        synchronized (context) {
            if (driverId.equals(context.getCurrentDriverId())) {
                offerId = context.getCurrentOfferId();
                context.cancelTimeout();
                context.setCurrentDriverId(null);
                context.setCurrentOfferId(null);
                activeDispatches.remove(rideId, context);
            }
        }
        if (offerId != null) {
            sendOfferClosed(driverId, rideId, offerId, "ACCEPTED");
        }
    }

    /**
     * Dừng mời tài xế khi hành khách hủy chuyến (UC-13). Gọi sau khi transaction hủy đã commit
     * để không dừng điều phối của một chuyến bị rollback.
     */
    public void cancelDispatch(Long rideId) {
        DispatchContext context = activeDispatches.remove(rideId);
        dispatchPersistenceService.cancelPendingOffers(rideId);
        if (context == null) return;

        Long driverId;
        Long offerId;
        synchronized (context) {
            driverId = context.getCurrentDriverId();
            offerId = context.getCurrentOfferId();
            context.cancelTimeout();
            context.setCurrentDriverId(null);
            context.setCurrentOfferId(null);
        }
        if (driverId != null && offerId != null) {
            sendOfferClosed(driverId, rideId, offerId, "RIDE_CANCELLED");
        }
    }

    private void sendOfferClosed(Long driverId, Long rideId, Long offerId, String reason) {
        if (offerId == null) return;
        Instant now = Instant.now(clock);
        messagingTemplate.convertAndSendToUser(driverId.toString(), "/queue/ride-offers",
                new OfferClosedEvent("OFFER_CLOSED", 1, UUID.randomUUID().toString(), now,
                        new OfferClosedPayload(offerId, rideId, reason)));
    }

    private void handleNoMoreCandidates(Long rideId) {
        DispatchContext context = activeDispatches.get(rideId);
        if (context == null) return;

        int radius;
        synchronized (context) {
            radius = context.getCurrentRadiusKm();
            if (radius == 3) {
                context.setCurrentRadiusKm(5);
            } else if (radius == 5) {
                context.setCurrentRadiusKm(7);
            }
        }

        if (radius < 7) {
            findAndInviteNextCandidate(rideId);
        } else {
            activeDispatches.remove(rideId, context);
            dispatchPersistenceService.cancelRideWithoutDrivers(rideId);
        }
    }

    private static class DispatchContext {
        private final VehicleType vehicle;
        private final double pickupLat;
        private final double pickupLng;
        private volatile int currentRadiusKm = 3;
        private Long currentDriverId;
        private Long currentOfferId;
        private final List<Long> rejectedDriverIds = new ArrayList<>();
        /** Tài xế bị chuyến khác giành lời mời đúng lúc ghi; không mời lại cho chuyến này. */
        private final Set<Long> unavailableDriverIds = new HashSet<>();
        private ScheduledFuture<?> currentTimeoutTask;

        public DispatchContext(double pickupLat, double pickupLng, VehicleType vehicle) {
            this.vehicle = vehicle;
            this.pickupLat = pickupLat;
            this.pickupLng = pickupLng;
        }

        public double getPickupLat() { return pickupLat; }
        public double getPickupLng() { return pickupLng; }
        public int getCurrentRadiusKm() { return currentRadiusKm; }
        public void setCurrentRadiusKm(int radius) { this.currentRadiusKm = radius; }
        public List<Long> getRejectedDriverIds() { return rejectedDriverIds; }
        public Set<Long> getUnavailableDriverIds() { return unavailableDriverIds; }
        public Long getCurrentDriverId() { return currentDriverId; }
        public void setCurrentDriverId(Long currentDriverId) { this.currentDriverId = currentDriverId; }
        public Long getCurrentOfferId() { return currentOfferId; }
        public void setCurrentOfferId(Long currentOfferId) { this.currentOfferId = currentOfferId; }

        public void setCurrentTimeoutTask(ScheduledFuture<?> task) {
            cancelTimeout();
            this.currentTimeoutTask = task;
        }

        public void cancelTimeout() {
            if (currentTimeoutTask != null && !currentTimeoutTask.isDone()) {
                currentTimeoutTask.cancel(false);
            }
        }
    }
}
