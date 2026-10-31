package com.example.Brag.carpool;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.error.ErrorCodes;
import com.example.Brag.common.security.UserIdPrincipal;
import org.springframework.security.authentication.AnonymousAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;

@Component
public class CarpoolActorResolver {

    public long requireDriverId() {
        Authentication authentication = SecurityContextHolder.getContext().getAuthentication();
        if (authentication == null || !authentication.isAuthenticated()
                || authentication instanceof AnonymousAuthenticationToken) {
            throw ApiException.unauthorized(ErrorCodes.UNAUTHORIZED, "Vui lòng đăng nhập");
        }

        boolean isDriver = authentication.getAuthorities().stream()
                .anyMatch(authority -> "ROLE_DRIVER".equals(authority.getAuthority()));
        if (!isDriver) {
            throw ApiException.forbidden("Chỉ tài xế mới được đăng chuyến ghép");
        }

        if (authentication.getPrincipal() instanceof UserIdPrincipal principal && principal.userId() > 0) {
            return principal.userId();
        }
        throw ApiException.unauthorized(ErrorCodes.UNAUTHORIZED,
                "Tài khoản đăng nhập chưa cung cấp mã người dùng cho chức năng xe ghép");
    }
}
