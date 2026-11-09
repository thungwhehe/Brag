package com.example.Brag.admin;

import com.example.Brag.admin.dto.UpdateUserStatusRequest;
import com.example.Brag.auth.security.AuthUser;
import com.example.Brag.user.dto.UserResponse;
import jakarta.validation.Valid;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** Quản lý tài khoản cho Admin (Postman thư mục 06). Chỉ ADMIN: đã chặn ở SecurityConfig cho /api/v1/admin/**. */
@RestController
@RequestMapping("/api/v1/admin/users")
public class AdminUserController {

    private final AdminUserService adminUserService;

    public AdminUserController(AdminUserService adminUserService) {
        this.adminUserService = adminUserService;
    }

    /** UC-04: khóa / mở khóa tài khoản. */
    @PatchMapping("/{userId}/status")
    public UserResponse updateStatus(@AuthenticationPrincipal AuthUser me, @PathVariable Long userId,
                                     @Valid @RequestBody UpdateUserStatusRequest request) {
        return adminUserService.updateStatus(me.id(), userId, request.active());
    }
}
