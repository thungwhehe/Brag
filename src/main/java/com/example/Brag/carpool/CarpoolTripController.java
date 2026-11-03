package com.example.Brag.carpool;

import com.example.Brag.auth.security.AuthUser;
import jakarta.validation.Valid;
import java.net.URI;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** Xe ghép (Postman thư mục 07). Mã tài xế lấy từ JWT, client không gửi driverId. */
@RestController
@RequestMapping("/api/v1/carpool/trips")
public class CarpoolTripController {

    private final CarpoolTripService service;

    public CarpoolTripController(CarpoolTripService service) {
        this.service = service;
    }

    @PostMapping
    @PreAuthorize("hasRole('DRIVER')")
    public ResponseEntity<CarpoolTripResponse> createTrip(@AuthenticationPrincipal AuthUser me,
                                                          @Valid @RequestBody CreateCarpoolTripRequest request) {
        CarpoolTripResponse response = service.createTrip(me.id(), request);
        return ResponseEntity.created(URI.create("/api/v1/carpool/trips/" + response.id())).body(response);
    }
}
