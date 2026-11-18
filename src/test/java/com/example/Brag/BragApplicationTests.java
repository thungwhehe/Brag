package com.example.Brag;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.support.IntegrationTestBase;
import org.junit.jupiter.api.Test;

/** Khởi động toàn bộ ứng dụng với PostgreSQL (Testcontainers): chạy bằng `./gradlew integrationTest`. */
class BragApplicationTests extends IntegrationTestBase {

	@Test
	void contextLoads() {
	}

	/** Kiểm tra chính IntegrationTestBase: user tạo bằng helper gọi được API với JWT của mình. */
	@Test
	void helperUser_callsUsersMe() throws Exception {
		TestUser driver = createDriver();

		mvc.perform(withAuth(get("/api/v1/users/me"), driver))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.id").value(driver.id()))
				.andExpect(jsonPath("$.email").value(driver.email()))
				.andExpect(jsonPath("$.role").value("DRIVER"));
	}

}
