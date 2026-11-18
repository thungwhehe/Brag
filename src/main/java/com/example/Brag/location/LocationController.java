package com.example.Brag.location;

import com.example.Brag.auth.security.AuthUser;
import com.example.Brag.location.dto.UpdateLocationRequest;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/**
 * API vị trí tài xế (Postman thư mục 02, UC-09). Chỉ tài xế cập nhật vị trí của chính mình,
 * mã tài xế lấy từ Principal nên không tin id trong body.
 */
@RestController
@RequestMapping("/api/v1/drivers/me")
public class LocationController {

    private final LocationService locationService;

    public LocationController(LocationService locationService) {
        this.locationService = locationService;
    }

    @PutMapping("/location")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    @PreAuthorize("hasRole('DRIVER')")
    public void updateLocation(@AuthenticationPrincipal AuthUser currentUser,
                               @Valid @RequestBody UpdateLocationRequest request) {
        locationService.updateLocation(currentUser.id(), request.lat(), request.lng());
    }
}
