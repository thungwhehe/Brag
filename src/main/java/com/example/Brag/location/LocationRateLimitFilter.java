package com.example.Brag.location;

import com.example.Brag.auth.security.AuthUser;
import com.example.Brag.auth.security.SecurityErrorWriter;
import com.example.Brag.common.error.ErrorCodes;
import com.example.Brag.user.Role;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.filter.OncePerRequestFilter;

/**
 * NFR-08: chặn request thứ 31 trở đi tới {@code PUT /api/v1/drivers/me/location} trong một phút,
 * trả 429 kèm {@code Retry-After} đúng hợp đồng Postman.
 *
 * <p>Filter chạy sau chuỗi Spring Security nên đọc được {@link AuthUser} từ SecurityContext.
 * Request của vai trò khác được để lớp phân quyền xử lý (403).
 */
public class LocationRateLimitFilter extends OncePerRequestFilter {

    static final String LOCATION_PATH = "/api/v1/drivers/me/location";
    static final long RETRY_AFTER_SECONDS = 2;

    private final LocationRateLimiter rateLimiter;
    private final SecurityErrorWriter errorWriter;

    public LocationRateLimitFilter(LocationRateLimiter rateLimiter, SecurityErrorWriter errorWriter) {
        this.rateLimiter = rateLimiter;
        this.errorWriter = errorWriter;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        if (!"PUT".equalsIgnoreCase(request.getMethod()) || !LOCATION_PATH.equals(request.getRequestURI())) {
            chain.doFilter(request, response);
            return;
        }

        Authentication authentication = SecurityContextHolder.getContext().getAuthentication();
        if (authentication != null && authentication.getPrincipal() instanceof AuthUser currentUser
                && currentUser.role() == Role.DRIVER && !rateLimiter.tryConsume(currentUser.id())) {
            response.setHeader(HttpHeaders.RETRY_AFTER, String.valueOf(RETRY_AFTER_SECONDS));
            errorWriter.write(request, response, HttpStatus.TOO_MANY_REQUESTS, ErrorCodes.RATE_LIMITED,
                    "Bạn gửi quá nhiều yêu cầu, thử lại sau " + RETRY_AFTER_SECONDS + " giây");
            return;
        }

        chain.doFilter(request, response);
    }
}
