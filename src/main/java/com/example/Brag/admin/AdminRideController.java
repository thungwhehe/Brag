package com.example.Brag.admin;

import com.example.Brag.admin.dto.AdminRideDetailResponse;
import com.example.Brag.admin.dto.AdminRideResponse;
import com.example.Brag.common.web.PageResponse;
import com.example.Brag.dispatch.RideStatus;
import java.time.LocalDate;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/** Lịch sử chuyến cho Admin (Postman thư mục 06, FR-16). Chỉ ADMIN: đã chặn ở SecurityConfig cho /api/v1/admin/**. */
@RestController
@RequestMapping("/api/v1/admin/rides")
public class AdminRideController {

    private final AdminRideService adminRideService;

    public AdminRideController(AdminRideService adminRideService) {
        this.adminRideService = adminRideService;
    }

    @GetMapping
    public PageResponse<AdminRideResponse> list(
            @RequestParam(required = false) RideStatus status,
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "20") int size) {
        return adminRideService.listRides(status, from, to, page, size);
    }

    @GetMapping("/{rideId}")
    public AdminRideDetailResponse detail(@PathVariable Long rideId) {
        return adminRideService.getRide(rideId);
    }
}
