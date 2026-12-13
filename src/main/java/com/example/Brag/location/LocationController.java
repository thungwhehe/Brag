package com.example.Brag.location;

import com.example.Brag.auth.security.AuthUser;
import com.example.Brag.location.dto.DriverAvailabilityRequest;
import com.example.Brag.location.dto.DriverAvailabilityResponse;
import com.example.Brag.location.dto.UpdateLocationRequest;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/**
 * API trạng thái và vị trí tài xế (Postman thư mục 02, UC-08 và UC-09).
 * Chỉ tài xế cập nhật trạng thái của chính mình, mã tài xế lấy từ Principal.
 */
@RestController
@RequestMapping("/api/v1/drivers/me")
public class LocationController {

    private final LocationService locationService;
    private final DriverAvailabilityService driverAvailabilityService;

    public LocationController(LocationService locationService,
                              DriverAvailabilityService driverAvailabilityService) {
        this.locationService = locationService;
        this.driverAvailabilityService = driverAvailabilityService;
    }

    @PatchMapping("/availability")
    @PreAuthorize("hasRole('DRIVER')")
    public DriverAvailabilityResponse setAvailability(@AuthenticationPrincipal AuthUser currentUser,
                                                     @Valid @RequestBody DriverAvailabilityRequest request) {
        return driverAvailabilityService.setAvailability(currentUser.id(), request.online());
    }

    @PutMapping("/location")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    @PreAuthorize("hasRole('DRIVER')")
    public void updateLocation(@AuthenticationPrincipal AuthUser currentUser,
                               @Valid @RequestBody UpdateLocationRequest request) {
        locationService.updateLocation(currentUser.id(), request.lat(), request.lng());
    }
}
