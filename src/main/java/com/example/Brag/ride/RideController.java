package com.example.Brag.ride;

import com.example.Brag.auth.security.AuthUser;
import com.example.Brag.common.web.PageResponse;
import com.example.Brag.ride.dto.CancelRideRequest;
import com.example.Brag.ride.dto.CreateRideRequest;
import com.example.Brag.ride.dto.DriverLocationResponse;
import com.example.Brag.ride.dto.EstimateRideRequest;
import com.example.Brag.ride.dto.RideResponse;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/** API đặt chuyến, ước tính cước và hủy chuyến (Postman thư mục 03 và 05). */
@RestController
@RequestMapping("/api/v1/rides")
public class RideController {

    private final RideService rideService;

    public RideController(RideService rideService) {
        this.rideService = rideService;
    }

    @PostMapping("/estimate")
    @PreAuthorize("hasRole('PASSENGER')")
    public FareCalculator.FareEstimate estimate(@Valid @RequestBody EstimateRideRequest request) {
        return rideService.estimate(request);
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    @PreAuthorize("hasRole('PASSENGER')")
    public RideResponse create(@AuthenticationPrincipal AuthUser currentUser,
                               @Valid @RequestBody CreateRideRequest request) {
        return rideService.createRide(currentUser.id(), request);
    }

    @GetMapping("/current")
    @PreAuthorize("hasRole('PASSENGER')")
    public ResponseEntity<RideResponse> current(@AuthenticationPrincipal AuthUser currentUser) {
        return rideService.currentRide(currentUser.id())
                .map(ResponseEntity::ok)
                .orElseGet(() -> ResponseEntity.noContent().build());
    }

    @GetMapping("/history")
    @PreAuthorize("hasRole('PASSENGER')")
    public PageResponse<RideResponse> history(@AuthenticationPrincipal AuthUser currentUser,
                                              @RequestParam(defaultValue = "0") int page,
                                              @RequestParam(defaultValue = "10") int size) {
        return rideService.getHistory(currentUser.id(), page, size);
    }

    @GetMapping("/{rideId}")
    public RideResponse getRide(@AuthenticationPrincipal AuthUser currentUser,
                                @PathVariable Long rideId) {
        return rideService.getRide(currentUser.id(), currentUser.role(), rideId);
    }

    @PostMapping("/{rideId}/cancel")
    @PreAuthorize("hasRole('PASSENGER')")
    public RideResponse cancel(@AuthenticationPrincipal AuthUser currentUser,
                               @PathVariable Long rideId,
                               @Valid @RequestBody CancelRideRequest request) {
        return rideService.cancelRide(currentUser.id(), rideId, request);
    }

    @PostMapping("/{rideId}/arrive")
    @PreAuthorize("hasRole('DRIVER')")
    public RideResponse arrive(@AuthenticationPrincipal AuthUser currentUser,
                               @PathVariable Long rideId) {
        return rideService.driverArrive(currentUser.id(), rideId);
    }

    @PostMapping("/{rideId}/start")
    @PreAuthorize("hasRole('DRIVER')")
    public RideResponse start(@AuthenticationPrincipal AuthUser currentUser,
                              @PathVariable Long rideId) {
        return rideService.driverStart(currentUser.id(), rideId);
    }

    @PostMapping("/{rideId}/complete")
    @PreAuthorize("hasRole('DRIVER')")
    public RideResponse complete(@AuthenticationPrincipal AuthUser currentUser,
                                 @PathVariable Long rideId) {
        return rideService.driverComplete(currentUser.id(), rideId);
    }

    @GetMapping("/{rideId}/driver-location")
    public DriverLocationResponse driverLocation(@AuthenticationPrincipal AuthUser currentUser,
                                                 @PathVariable Long rideId) {
        return rideService.getDriverLocation(currentUser.id(), currentUser.role(), rideId);
    }
}
