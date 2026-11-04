package com.example.Brag.support;

import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.context.annotation.Bean;
import org.testcontainers.postgresql.PostgreSQLContainer;

/**
 * PostgreSQL 16 trong container cho integration test (cùng image với docker-compose.yml).
 * {@link ServiceConnection} tự ghi đè spring.datasource.* nên không đụng DB dev ở cổng 55432.
 * Flyway chạy migration V1, V2 lên container khi context khởi động.
 * Mọi IT dùng chung một Spring context (cùng cấu hình) nên chỉ bật một container cho cả lần chạy.
 */
@TestConfiguration(proxyBeanMethods = false)
public class PostgresContainerConfig {

    @Bean
    @ServiceConnection
    PostgreSQLContainer postgresContainer() {
        return new PostgreSQLContainer("postgres:16");
    }
}
