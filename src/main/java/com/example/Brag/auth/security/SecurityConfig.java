package com.example.Brag.auth.security;

import com.example.Brag.user.UserRepository;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.security.config.Customizer;
import org.springframework.security.config.annotation.method.configuration.EnableMethodSecurity;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configuration.EnableWebSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.UsernamePasswordAuthenticationFilter;

/**
 * Quy tắc phân quyền của toàn hệ thống.
 *
 * <ul>
 *   <li>Không cần token: POST /api/v1/auth/register, POST /api/v1/auth/login, /ws/** (STOMP tự kiểm tra
 *       JWT ở frame CONNECT).</li>
 *   <li>/api/v1/admin/**: chỉ ADMIN.</li>
 *   <li>Endpoint chỉ dành cho một vai trò (DRIVER, PASSENGER): khai báo ở đây theo URL. Spring validate
 *       {@code @Valid @RequestBody} trước khi chạy {@code @PreAuthorize}, nên nếu chỉ dùng {@code @PreAuthorize}
 *       thì người sai vai trò gửi body sai nhận 400 kèm chi tiết từng trường thay vì 403. Controller vẫn giữ
 *       {@code @PreAuthorize} như lớp bảo vệ thứ hai. Thêm endpoint theo vai trò thì thêm dòng ở đây và ở
 *       {@code RoleMatrixIT}.</li>
 *   <li>Còn lại: cần đăng nhập.</li>
 * </ul>
 */
@Configuration
@EnableWebSecurity
@EnableMethodSecurity
public class SecurityConfig {

    @Bean
    public SecurityFilterChain securityFilterChain(HttpSecurity http, JwtService jwtService,
                                                   UserRepository userRepository,
                                                   SecurityErrorWriter errorWriter) throws Exception {
        http
                .cors(Customizer.withDefaults())
                .csrf(AbstractHttpConfigurer::disable)
                .httpBasic(AbstractHttpConfigurer::disable)
                .formLogin(AbstractHttpConfigurer::disable)
                .logout(AbstractHttpConfigurer::disable)
                .sessionManagement(s -> s.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .authorizeHttpRequests(auth -> auth
                        .requestMatchers(HttpMethod.POST, "/api/v1/auth/register", "/api/v1/auth/login").permitAll()
                        .requestMatchers("/ws/**", "/error").permitAll()
                        .requestMatchers("/api/v1/admin/**").hasRole("ADMIN")
                        .requestMatchers("/api/v1/drivers/me/**").hasRole("DRIVER")
                        // 03 + 05: hành khách đặt, hủy chuyến; tài xế nhận, từ chối, cập nhật vòng đời
                        .requestMatchers(HttpMethod.POST, "/api/v1/rides/estimate", "/api/v1/rides",
                                "/api/v1/rides/*/cancel").hasRole("PASSENGER")
                        .requestMatchers(HttpMethod.POST, "/api/v1/rides/*/accept", "/api/v1/rides/*/reject",
                                "/api/v1/rides/*/arrive", "/api/v1/rides/*/start", "/api/v1/rides/*/complete")
                        .hasRole("DRIVER")
                        .requestMatchers(HttpMethod.POST, "/api/v1/carpool/trips").hasRole("DRIVER")
                        .requestMatchers(HttpMethod.GET, "/api/v1/carpool/trips/mine",
                                "/api/v1/carpool/trips/*/bookings").hasRole("DRIVER")
                        .requestMatchers(HttpMethod.GET, "/api/v1/carpool/bookings/mine").hasRole("PASSENGER")
                        .requestMatchers(HttpMethod.POST, "/api/v1/carpool/trips/*/start",
                                "/api/v1/carpool/trips/*/complete", "/api/v1/carpool/bookings/*/pickup").hasRole("DRIVER")
                        .requestMatchers(HttpMethod.POST, "/api/v1/carpool/trips/*/bookings").hasRole("PASSENGER")
                        .anyRequest().authenticated())
                .exceptionHandling(e -> e
                        .authenticationEntryPoint(errorWriter)
                        .accessDeniedHandler(errorWriter))
                .addFilterBefore(new JwtAuthFilter(jwtService, userRepository, errorWriter),
                        UsernamePasswordAuthenticationFilter.class);
        return http.build();
    }

    @Bean
    public PasswordEncoder passwordEncoder() {
        return new BCryptPasswordEncoder();
    }
}
