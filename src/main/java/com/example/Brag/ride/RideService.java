package com.example.Brag.ride;

import org.springframework.beans.factory.annotation.Autowired;
import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.error.ErrorCodes;
import com.example.Brag.common.web.PageResponse;
import com.example.Brag.dispatch.CascadeDispatchService;
import com.example.Brag.dispatch.RideAction;
import com.example.Brag.dispatch.RideStateMachine;
import com.example.Brag.dispatch.RideStatus;
import com.example.Brag.ride.dto.CancelRideRequest;
import com.example.Brag.ride.dto.CreateRideRequest;
import com.example.Brag.ride.dto.DriverLocationResponse;
import com.example.Brag.ride.dto.EstimateRideRequest;
import com.example.Brag.ride.dto.RideResponse;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.DriverProfileRepository;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import java.math.BigDecimal;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.Set;
import java.util.function.Function;
import java.util.stream.Collectors;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.core.NestedExceptionUtils;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

/** Nghiệp vụ đặt chuyến, ước tính cước và hủy chuyến (UC-10, UC-11, UC-12, UC-13). */
@Service
public class RideService {

    private static final List<RideStatus> ACTIVE_STATUSES = List.of(
            RideStatus.SEARCHING,
            RideStatus.DISPATCHING,
            RideStatus.ACCEPTED,
            RideStatus.ARRIVED,
            RideStatus.IN_PROGRESS);

    static final int MAX_HISTORY_PAGE_SIZE = 100;

    private static final List<RideStatus> SEARCHING_STATUSES = List.of(
            RideStatus.SEARCHING,
            RideStatus.DISPATCHING);

    /** Postman: stale = true khi vị trí cũ hơn 30 giây. */
    private static final Duration LOCATION_STALE_AFTER = Duration.ofSeconds(30);

    private static final List<RideStatus> LOCATION_STATUSES = List.of(
            RideStatus.ACCEPTED,
            RideStatus.ARRIVED,
            RideStatus.IN_PROGRESS);

    private final GoongRoads roads;
    private final RideRepository rideRepository;
    private final UserRepository userRepository;
    private final DriverProfileRepository driverProfileRepository;
    private final FareCalculator fareCalculator;
    private final CascadeDispatchService cascadeDispatchService;
    private final ApplicationEventPublisher events;

    public RideService(RideRepository rideRepository,
                       UserRepository userRepository,
                       DriverProfileRepository driverProfileRepository,
                       FareCalculator fareCalculator,
                       CascadeDispatchService cascadeDispatchService,
                       ApplicationEventPublisher events) {
        this(rideRepository, userRepository, driverProfileRepository, fareCalculator, cascadeDispatchService,
                events, new GoongRoads(""));
    }

    @Autowired
    public RideService(RideRepository rideRepository, UserRepository userRepository,
                       DriverProfileRepository driverProfileRepository, FareCalculator fareCalculator,
                       CascadeDispatchService cascadeDispatchService, ApplicationEventPublisher events,
                       GoongRoads roads) {
        this.roads = roads;
        this.rideRepository = rideRepository;
        this.userRepository = userRepository;
        this.driverProfileRepository = driverProfileRepository;
        this.fareCalculator = fareCalculator;
        this.cascadeDispatchService = cascadeDispatchService;
        this.events = events;
    }

    /** UC-10: chỉ tính toán, không ghi CSDL. Hệ số cao điểm tính theo demand/supply (FR-28). */
    @Transactional(readOnly = true)
    public FareCalculator.FareEstimate estimate(EstimateRideRequest request) {
        var road = roads.quote(request.pickup(), request.dropoff(), request.vehicleType(), request.routeId());
        return fareCalculator.estimate(request.vehicleType(), road.km(),
                currentSurgeMultiplier()).withRoute(road.id());
    }

    /** UC-11: tạo chuyến SEARCHING, chốt cước và kích hoạt Cascade Dispatch sau khi commit. */
    @Transactional
    public RideResponse createRide(Long passengerId, CreateRideRequest request) {
        if (rideRepository.existsByPassengerIdAndStatusIn(passengerId, ACTIVE_STATUSES)) {
            throw activeRideExists();
        }

        User passenger = userRepository.findById(passengerId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy người dùng"));

        var road = roads.quote(request.pickup(), request.dropoff(), request.vehicleType(), request.routeId());
        FareCalculator.FareEstimate estimate = fareCalculator.estimate(request.vehicleType(), road.km(),
                currentSurgeMultiplier()).withRoute(road.id());

        // Surge follows live demand/supply, so the fare may move between quote and booking.
        // Only a higher fare needs the passenger's consent; a lower one is simply charged.
        if (request.expectedFare() != null && estimate.estimatedFare() > request.expectedFare()) {
            throw ApiException.conflict("FARE_CHANGED", "Cước đã tăng. Vui lòng tải lại báo giá.");
        }

        Ride ride = new Ride(passenger,
                request.pickup().lat(), request.pickup().lng(), request.pickup().address(),
                request.dropoff().lat(), request.dropoff().lng(), request.dropoff().address(),
                BigDecimal.valueOf(estimate.distanceKm()),
                BigDecimal.valueOf(estimate.surgeMultiplier()),
                estimate.estimatedFare());

        ride.setVehicleType(request.vehicleType());
        ride.setRouteId(road.id());
        Ride saved;
        try {
            saved = rideRepository.saveAndFlush(ride);
        } catch (DataIntegrityViolationException e) {
            String cause = String.valueOf(NestedExceptionUtils.getMostSpecificCause(e).getMessage());
            if (cause.contains("ux_rides_active_passenger")) {
                throw activeRideExists();
            }
            throw e;
        }

        Long rideId = saved.getId();
        double pickupLat = request.pickup().lat();
        double pickupLng = request.pickup().lng();
        afterCommit(() -> cascadeDispatchService.startDispatch(rideId, pickupLat, pickupLng, request.vehicleType()));

        return RideResponse.from(saved, null);
    }

    /** UC-12: xem chi tiết chuyến; chỉ hành khách, tài xế của chuyến hoặc Admin. */
    @Transactional(readOnly = true)
    public RideResponse getRide(Long requesterId, Role role, Long rideId) {
        Ride ride = rideRepository.findById(rideId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy chuyến"));
        if (!canView(ride, requesterId, role)) {
            throw ApiException.forbidden("Bạn không có quyền xem chuyến này");
        }
        return toResponse(ride);
    }

    /** Chuyến đang hoạt động của hành khách, dùng khi Flutter kết nối lại WebSocket. */
    @Transactional(readOnly = true)
    public Optional<RideResponse> currentRide(Long passengerId) {
        return rideRepository
                .findFirstByPassengerIdAndStatusInOrderByCreatedAtDesc(passengerId, ACTIVE_STATUSES)
                .map(this::toResponse);
    }

    /** UC-12/FR-09: tài xế báo đã tới điểm đón. */
    @Transactional
    public RideResponse driverArrive(Long driverId, Long rideId) {
        return driverTransition(driverId, rideId, RideAction.ARRIVE);
    }

    /** UC-12/FR-09: tài xế báo đã đón khách và bắt đầu chuyến. */
    @Transactional
    public RideResponse driverStart(Long driverId, Long rideId) {
        return driverTransition(driverId, rideId, RideAction.START);
    }

    /** UC-12/FR-09: tài xế báo hoàn thành chuyến và được giải phóng khỏi chuyến. */
    @Transactional
    public RideResponse driverComplete(Long driverId, Long rideId) {
        return driverTransition(driverId, rideId, RideAction.COMPLETE);
    }

    /** UC-12/FR-06: vị trí mới nhất của tài xế cho hành khách, làm mới mỗi 5 giây. */
    @Transactional(readOnly = true)
    public DriverLocationResponse getDriverLocation(Long requesterId, Role role, Long rideId) {
        Ride ride = rideRepository.findById(rideId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy chuyến"));
        if (!canView(ride, requesterId, role)) {
            throw ApiException.forbidden("Bạn không có quyền xem chuyến này");
        }
        if (ride.getDriver() == null) {
            throw ApiException.conflict(ErrorCodes.INVALID_STATE_TRANSITION, "Chuyến chưa có tài xế");
        }
        if (!LOCATION_STATUSES.contains(ride.getStatus())) {
            throw ApiException.conflict(ErrorCodes.INVALID_STATE_TRANSITION,
                    "Chuyến đã kết thúc hoặc chưa bắt đầu");
        }

        DriverProfile profile = driverProfileRepository.findById(ride.getDriver().getId())
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy hồ sơ tài xế"));
        Instant updatedAt = profile.getLocationUpdatedAt();
        boolean stale = updatedAt == null
                || updatedAt.isBefore(Instant.now().minus(LOCATION_STALE_AFTER));

        return new DriverLocationResponse(ride.getId(), profile.getUserId(), profile.getLat(),
                profile.getLng(), updatedAt, stale);
    }

    /** FR-03: lịch sử chuyến của hành khách, mới nhất trước, có phân trang. */
    @Transactional(readOnly = true)
    public PageResponse<RideResponse> getHistory(Long passengerId, int page, int size) {
        PageRequest pageable = PageRequest.of(Math.max(page, 0),
                Math.clamp(size, 1, MAX_HISTORY_PAGE_SIZE), Sort.by("createdAt").descending());
        Page<Ride> rides = rideRepository.findByPassengerId(passengerId, pageable);

        Set<Long> driverIds = rides.getContent().stream()
                .map(Ride::getDriver)
                .filter(Objects::nonNull)
                .map(User::getId)
                .collect(Collectors.toSet());
        Map<Long, DriverProfile> profiles = driverProfileRepository.findAllById(driverIds).stream()
                .collect(Collectors.toMap(DriverProfile::getUserId, Function.identity()));

        return PageResponse.of(rides, ride -> RideResponse.from(ride,
                ride.getDriver() == null ? null : profiles.get(ride.getDriver().getId())));
    }

    /** UC-13: hủy chuyến với khóa bi quan, giải phóng tài xế và dừng điều phối sau khi commit. */
    @Transactional
    public RideResponse cancelRide(Long passengerId, Long rideId, CancelRideRequest request) {
        Ride ride = rideRepository.findByIdForUpdate(rideId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy chuyến"));
        if (!ride.getPassenger().getId().equals(passengerId)) {
            throw ApiException.forbidden("Bạn không phải chủ chuyến xe này");
        }
        if (ride.getStatus() == RideStatus.ARRIVED || ride.getStatus() == RideStatus.IN_PROGRESS) {
            throw ApiException.conflict(ErrorCodes.INVALID_STATE_TRANSITION,
                    "Không thể hủy khi tài xế đã tới điểm đón");
        }

        RideStatus previous = ride.getStatus();
        RideStatus next = RideStateMachine.next(previous, RideAction.CANCEL_BY_PASSENGER);

        DriverProfile driverProfile = null;
        if (ride.getDriver() != null) {
            driverProfile = driverProfileRepository.findByIdForUpdate(ride.getDriver().getId()).orElse(null);
            if (driverProfile != null && rideId.equals(driverProfile.getCurrentRideId())) {
                driverProfile.setCurrentRideId(null);
            }
        }

        ride.setStatus(next);
        ride.setCancelReason(request.reason().name());
        ride.setCancelledAt(Instant.now());
        RideResponse response = RideResponse.from(ride, driverProfile);
        events.publishEvent(new RideStatusChangedEvent(previous, response));

        Long cancelledRideId = ride.getId();
        afterCommit(() -> cascadeDispatchService.cancelDispatch(cancelledRideId));

        return response;
    }

    private RideResponse driverTransition(Long driverId, Long rideId, RideAction action) {
        Ride ride = rideRepository.findByIdForUpdate(rideId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy chuyến"));
        if (ride.getDriver() == null || !ride.getDriver().getId().equals(driverId)) {
            throw ApiException.forbidden("Bạn không phải tài xế của chuyến này");
        }

        RideStatus previous = ride.getStatus();
        RideStatus next = RideStateMachine.next(previous, action);
        Instant now = Instant.now();
        ride.setStatus(next);
        switch (action) {
            case ARRIVE -> ride.setArrivedAt(now);
            case START -> ride.setStartedAt(now);
            case COMPLETE -> {
                ride.setCompletedAt(now);
                driverProfileRepository.findByIdForUpdate(driverId).ifPresent(profile -> {
                    if (rideId.equals(profile.getCurrentRideId())) {
                        profile.setCurrentRideId(null);
                    }
                });
            }
            default -> throw new IllegalArgumentException("Hành động không hỗ trợ: " + action);
        }
        RideResponse response = toResponse(ride);
        events.publishEvent(new RideStatusChangedEvent(previous, response));
        return response;
    }

    private RideResponse toResponse(Ride ride) {
        DriverProfile driverProfile = null;
        if (ride.getDriver() != null) {
            driverProfile = driverProfileRepository.findById(ride.getDriver().getId()).orElse(null);
        }
        return RideResponse.from(ride, driverProfile);
    }

    private static boolean canView(Ride ride, Long requesterId, Role role) {
        if (role == Role.ADMIN) {
            return true;
        }
        if (ride.getPassenger().getId().equals(requesterId)) {
            return true;
        }
        return ride.getDriver() != null && ride.getDriver().getId().equals(requesterId);
    }

    /** FR-28: demand = số chuyến đang tìm xe, supply = số tài xế online sẵn sàng. */
    private double currentSurgeMultiplier() {
        int demand = Math.toIntExact(rideRepository.countByStatusIn(SEARCHING_STATUSES));
        int supply = Math.toIntExact(driverProfileRepository.countAvailableDrivers());
        return fareCalculator.calculateSurgeMultiplier(demand, supply);
    }

    private static ApiException activeRideExists() {
        return ApiException.conflict(ErrorCodes.ACTIVE_RIDE_EXISTS,
                "Bạn đang có một chuyến chưa kết thúc");
    }

    /** Chạy sau khi transaction commit để không mời tài xế cho chuyến bị rollback. */
    private static void afterCommit(Runnable action) {
        if (TransactionSynchronizationManager.isSynchronizationActive()) {
            TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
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
