package com.example.Brag.auth.security;

import com.example.Brag.user.Role;
import java.security.Principal;

/**
 * Người dùng đang đăng nhập, lấy trong Controller bằng {@code @AuthenticationPrincipal AuthUser me}.
 *
 * <p>getName() trả userId dạng chuỗi, khớp Principal của STOMP (xem docs/contracts/STOMP.md).
 */
public record AuthUser(Long id, String email, Role role) implements Principal {

    @Override
    public String getName() {
        return String.valueOf(id);
    }
}
