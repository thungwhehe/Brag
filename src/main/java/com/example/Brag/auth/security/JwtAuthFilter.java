package com.example.Brag.auth.security;

import com.example.Brag.common.error.ErrorCodes;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.util.List;
import java.util.Optional;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.filter.OncePerRequestFilter;

/**
 * Đọc header {@code Authorization: Bearer <token>}, nạp user từ DB và gắn vào SecurityContext.
 *
 * <ul>
 *   <li>Không có token hoặc token sai: bỏ qua, để SecurityConfig quyết định (API cần đăng nhập trả 401).</li>
 *   <li>Token đúng nhưng tài khoản đã bị khóa: trả ngay 403 ACCOUNT_LOCKED. Kiểm tra mỗi request,
 *       nên Admin khóa xong thì token cũ hết dùng được ngay (UC-04).</li>
 *   <li>Vai trò lấy từ DB, không lấy từ token, để đổi vai trò có hiệu lực ngay.</li>
 * </ul>
 *
 * <p>Không đánh dấu @Component để Spring Boot không tự đăng ký thêm một lần ở servlet container;
 * SecurityConfig tạo và gắn filter này vào chuỗi bảo mật.
 */
public class JwtAuthFilter extends OncePerRequestFilter {

    private static final String BEARER_PREFIX = "Bearer ";

    private final JwtService jwtService;
    private final UserRepository userRepository;
    private final SecurityErrorWriter errorWriter;

    public JwtAuthFilter(JwtService jwtService, UserRepository userRepository, SecurityErrorWriter errorWriter) {
        this.jwtService = jwtService;
        this.userRepository = userRepository;
        this.errorWriter = errorWriter;
    }

    /** Đăng ký, đăng nhập không cần token; bỏ qua cả khi client lỡ gửi token cũ của tài khoản bị khóa. */
    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) {
        return request.getRequestURI().startsWith("/api/v1/auth/");
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        String header = request.getHeader(HttpHeaders.AUTHORIZATION);
        if (header == null || !header.startsWith(BEARER_PREFIX)) {
            chain.doFilter(request, response);
            return;
        }

        Optional<User> user = jwtService.parse(header.substring(BEARER_PREFIX.length()).trim())
                .flatMap(claims -> userRepository.findById(claims.userId()));
        if (user.isEmpty()) {
            chain.doFilter(request, response);
            return;
        }

        User u = user.get();
        if (!u.isActive()) {
            errorWriter.write(request, response, HttpStatus.FORBIDDEN, ErrorCodes.ACCOUNT_LOCKED,
                    "Tài khoản đã bị khóa");
            return;
        }

        AuthUser principal = new AuthUser(u.getId(), u.getEmail(), u.getRole());
        var authentication = new UsernamePasswordAuthenticationToken(principal, null,
                List.of(new SimpleGrantedAuthority("ROLE_" + u.getRole().name())));
        SecurityContextHolder.getContext().setAuthentication(authentication);
        chain.doFilter(request, response);
    }
}
