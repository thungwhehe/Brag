package com.example.Brag.dispatch;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.concurrent.ThreadPoolTaskScheduler;

import java.time.Clock;

/**
 * Bean cho Cascade Dispatch: đồng hồ (thay được trong test) và bộ hẹn giờ 15 giây của lời mời.
 *
 * <p>Cấu hình STOMP (endpoint {@code /ws}, broker, xác thực JWT ở CONNECT) nằm ở
 * {@code location.WebSocketConfig} của TV3, theo docs/contracts/STOMP.md. Dispatch chỉ dùng
 * {@code SimpMessagingTemplate} để gửi lời mời.
 */
@Configuration
public class DispatchConfig {

    @Bean
    public Clock clock() {
        return Clock.systemUTC();
    }

    @Bean
    public ThreadPoolTaskScheduler taskScheduler() {
        ThreadPoolTaskScheduler scheduler = new ThreadPoolTaskScheduler();
        scheduler.setPoolSize(5);
        scheduler.setThreadNamePrefix("dispatch-scheduler-");
        return scheduler;
    }
}
