package com.example.Brag;

import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;

/** Khởi động toàn bộ ứng dụng nên cần PostgreSQL: chạy bằng `./gradlew integrationTest`. */
@Tag("integration")
@SpringBootTest
class BragApplicationTests {

	@Test
	void contextLoads() {
	}

}
