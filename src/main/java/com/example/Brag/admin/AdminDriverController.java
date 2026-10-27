package com.example.Brag.admin;

import com.example.Brag.admin.dto.CreateDriverRequest;
import com.example.Brag.admin.dto.DriverApprovalRequest;
import com.example.Brag.common.web.PageResponse;
import com.example.Brag.user.dto.DriverProfileResponse;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/** Quản lý tài xế cho Admin (Postman thư mục 06). Chỉ ADMIN: đã chặn ở SecurityConfig cho /api/v1/admin/**. */
@RestController
@RequestMapping("/api/v1/admin/drivers")
public class AdminDriverController {

    private final AdminDriverService adminDriverService;

    public AdminDriverController(AdminDriverService adminDriverService) {
        this.adminDriverService = adminDriverService;
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public DriverProfileResponse create(@Valid @RequestBody CreateDriverRequest request) {
        return adminDriverService.createDriver(request);
    }

    @GetMapping
    public PageResponse<DriverProfileResponse> list(@RequestParam(required = false) Boolean approved,
                                                    @RequestParam(required = false) Boolean online,
                                                    @RequestParam(required = false) String q,
                                                    @RequestParam(defaultValue = "0") int page,
                                                    @RequestParam(defaultValue = "20") int size) {
        return adminDriverService.listDrivers(approved, online, q, page, size);
    }

    @PatchMapping("/{driverId}/approval")
    public DriverProfileResponse setApproval(@PathVariable Long driverId,
                                             @Valid @RequestBody DriverApprovalRequest request) {
        return adminDriverService.setApproval(driverId, request.approved());
    }
}
