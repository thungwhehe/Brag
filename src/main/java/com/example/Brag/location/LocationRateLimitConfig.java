package com.example.Brag.location;

import com.example.Brag.auth.security.SecurityErrorWriter;
import org.springframework.boot.web.servlet.FilterRegistrationBean;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/**
 * Đăng ký {@link LocationRateLimitFilter} như một servlet filter thay vì WebMvcConfigurer,
 * để các slice {@code @WebMvcTest} không phải nạp bean này.
 *
 * <p>Thứ tự 0 chạy sau chuỗi Spring Security (order -100), nên SecurityContext đã có AuthUser.
 */
@Configuration
public class LocationRateLimitConfig {

    @Bean
    public FilterRegistrationBean<LocationRateLimitFilter> locationRateLimitFilter(
            LocationRateLimiter rateLimiter, SecurityErrorWriter errorWriter) {
        FilterRegistrationBean<LocationRateLimitFilter> registration =
                new FilterRegistrationBean<>(new LocationRateLimitFilter(rateLimiter, errorWriter));
        registration.addUrlPatterns("/*");
        registration.setOrder(0);
        return registration;
    }
}
