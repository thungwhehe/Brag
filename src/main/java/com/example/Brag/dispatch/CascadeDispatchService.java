package com.example.Brag.dispatch;

import com.example.Brag.common.GeoUtils;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.DriverProfileRepository;
import org.springframework.messaging.simp.SimpMessagingTemplate;
import org.springframework.scheduling.TaskScheduler;
import org.springframework.stereotype.Service;

import java.time.Clock;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ScheduledFuture;

@Service
public class CascadeDispatchService {

    private final DriverProfileRepository driverRepository;
    private final DriverRejectionRateRepository rejectionRateRepository;
    private final SimpMessagingTemplate messagingTemplate;
    private final TaskScheduler taskScheduler;
    private final Clock clock;

    private final ConcurrentHashMap<Long, DispatchContext> activeDispatches = new ConcurrentHashMap<>();

    // Record chuẩn hóa Payload STOMP theo tài liệu của nhóm
    public record RideOfferPayload(Long rideId, String type, long expiresAtEpoch) {}

    public CascadeDispatchService(
            DriverProfileRepository driverRepository,
            DriverRejectionRateRepository rejectionRateRepository,
            SimpMessagingTemplate messagingTemplate,
            TaskScheduler taskScheduler,
            Clock clock) {
        this.driverRepository = driverRepository;
        this.rejectionRateRepository = rejectionRateRepository;
        this.messagingTemplate = messagingTemplate;
        this.taskScheduler = taskScheduler;
        this.clock = clock;
    }

    public void startDispatch(Long rideId, double pickupLat, double pickupLng) {
        DispatchContext context = new DispatchContext(pickupLat, pickupLng);
        if (activeDispatches.putIfAbsent(rideId, context) == null) {
            findAndInviteNextCandidate(rideId);
        }
    }

    private void findAndInviteNextCandidate(Long rideId) {
        DispatchContext context = activeDispatches.get(rideId);
        if (context == null) return;

        List<DriverProfile> onlineDrivers = driverRepository.findAvailableDrivers();
        List<DriverCandidate> candidates = new ArrayList<>();
        for (DriverProfile driver : onlineDrivers) {
            // Đồng bộ khi đọc trạng thái rejected để đảm bảo dữ liệu nhất quán
            synchronized (context) {
                if (context.getRejectedDriverIds().contains(driver.getUserId())) {
                    continue;
                }
            }

            double distanceKm = GeoUtils.haversineKmRaw(
                    context.getPickupLat(), context.getPickupLng(),
                    driver.getLat(), driver.getLng()
            );

            if (distanceKm <= context.getCurrentRadiusKm()) {
                double rejectionRate = rejectionRateRepository.findSevenDayRejectionRate(driver.getUserId());
                candidates.add(new DriverCandidate(driver.getUserId(), distanceKm, rejectionRate));
            }
        }

        if (candidates.isEmpty()) {
            handleNoMoreCandidates(rideId);
        } else {
            Collections.sort(candidates);
            inviteDriver(rideId, candidates.get(0).getDriverId());
        }
    }

    private void inviteDriver(Long rideId, Long driverId) {
        DispatchContext context = activeDispatches.get(rideId);
        if (context == null) return;

        Instant expiresAt = Instant.now(clock).plusSeconds(15);

        // Khóa ngữ cảnh trước khi thay đổi trạng thái mời
        synchronized (context) {
            context.setCurrentDriverId(driverId);

            messagingTemplate.convertAndSendToUser(
                    driverId.toString(),
                    "/queue/ride-offers",
                    new RideOfferPayload(rideId, "RIDE_OFFER", expiresAt.toEpochMilli())
            );

            ScheduledFuture<?> timeoutTask = taskScheduler.schedule(() -> {
                handleDriverRejectionOrTimeout(rideId, driverId);
            }, expiresAt);

            context.setCurrentTimeoutTask(timeoutTask);
        }
    }

    public void handleDriverRejectionOrTimeout(Long rideId, Long driverId) {
        DispatchContext context = activeDispatches.get(rideId);
        if (context == null) return;

        boolean shouldFindNext = false;

        // Khóa Monitor: Đảm bảo tác vụ timeout và thao tác ấn nút không dẫm chân lên nhau
        synchronized (context) {
            if (driverId.equals(context.getCurrentDriverId())) {
                context.cancelTimeout();
                context.getRejectedDriverIds().add(driverId);
                context.setCurrentDriverId(null);
                shouldFindNext = true;
            }
        }

        // Tách lệnh gọi đệ quy ra khỏi block synchronized để tránh deadlock (deadlock-free design)
        if (shouldFindNext) {
            findAndInviteNextCandidate(rideId);
        }
    }

    public void handleDriverAcceptance(Long rideId, Long driverId) {
        DispatchContext context = activeDispatches.get(rideId);
        if (context == null) return;

        synchronized (context) {
            if (driverId.equals(context.getCurrentDriverId())) {
                context.cancelTimeout();
                context.setCurrentDriverId(null);
                activeDispatches.remove(rideId, context);
            }
        }
    }

    /**
     * Dừng mời tài xế khi hành khách hủy chuyến (UC-13). Gọi sau khi transaction hủy đã commit
     * để không dừng điều phối của một chuyến bị rollback.
     */
    public void cancelDispatch(Long rideId) {
        DispatchContext context = activeDispatches.remove(rideId);
        if (context == null) return;

        synchronized (context) {
            context.cancelTimeout();
            context.setCurrentDriverId(null);
        }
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
            // State Machine -> CANCELLED
        }
    }

    private static class DispatchContext {
        private final double pickupLat;
        private final double pickupLng;
        private volatile int currentRadiusKm = 3;
        private Long currentDriverId;
        private final List<Long> rejectedDriverIds = new ArrayList<>();
        private ScheduledFuture<?> currentTimeoutTask;

        public DispatchContext(double pickupLat, double pickupLng) {
            this.pickupLat = pickupLat;
            this.pickupLng = pickupLng;
        }

        public double getPickupLat() { return pickupLat; }
        public double getPickupLng() { return pickupLng; }
        public int getCurrentRadiusKm() { return currentRadiusKm; }
        public void setCurrentRadiusKm(int radius) { this.currentRadiusKm = radius; }
        public List<Long> getRejectedDriverIds() { return rejectedDriverIds; }
        public Long getCurrentDriverId() { return currentDriverId; }
        public void setCurrentDriverId(Long currentDriverId) { this.currentDriverId = currentDriverId; }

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
