package com.example.Brag.security;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.request;

import com.example.Brag.support.IntegrationTestBase;
import com.example.Brag.user.Role;
import java.util.ArrayList;
import java.util.EnumSet;
import java.util.List;
import java.util.Set;
import java.util.stream.Stream;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.Arguments;
import org.junit.jupiter.params.provider.MethodSource;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

/**
 * Ma trận phân quyền: mọi endpoint đã có × (không token, PASSENGER, DRIVER, ADMIN).
 *
 * <ul>
 *   <li>Không token → 401 {@code UNAUTHORIZED}.</li>
 *   <li>Sai vai trò → 403 {@code FORBIDDEN}, kể cả khi body sai (vai trò phải được kiểm tra trước dữ liệu).</li>
 *   <li>Đúng vai trò → không phải 401/403 (200, 204, 400 hoặc 404 tùy dữ liệu).</li>
 * </ul>
 * Request dùng id không tồn tại hoặc body rỗng để không tạo dữ liệu. Thêm endpoint mới thì thêm một dòng vào
 * {@link #ENDPOINTS}.
 */
class RoleMatrixIT extends IntegrationTestBase {

    private static final long MISSING_ID = 999_999_999L;
    private static final Set<Role> ANY_USER = EnumSet.allOf(Role.class);

    private record Endpoint(HttpMethod method, String path, String body, Set<Role> allowed) {
        @Override
        public String toString() {
            return method + " " + path;
        }
    }

    private static final List<Endpoint> ENDPOINTS = List.of(
            new Endpoint(HttpMethod.GET, "/api/v1/users/me", null, ANY_USER),

            // 06 Admin: chặn theo URL ở SecurityConfig
            new Endpoint(HttpMethod.POST, "/api/v1/admin/drivers", "{}", EnumSet.of(Role.ADMIN)),
            new Endpoint(HttpMethod.GET, "/api/v1/admin/drivers", null, EnumSet.of(Role.ADMIN)),
            new Endpoint(HttpMethod.PATCH, "/api/v1/admin/drivers/" + MISSING_ID + "/approval",
                    "{\"approved\":true}", EnumSet.of(Role.ADMIN)),
            new Endpoint(HttpMethod.PATCH, "/api/v1/admin/users/" + MISSING_ID + "/status",
                    "{\"active\":true}", EnumSet.of(Role.ADMIN)),
            new Endpoint(HttpMethod.GET, "/api/v1/admin/rides", null, EnumSet.of(Role.ADMIN)),
            new Endpoint(HttpMethod.GET, "/api/v1/admin/rides/" + MISSING_ID, null, EnumSet.of(Role.ADMIN)),

            // 02 Tài xế
            new Endpoint(HttpMethod.PATCH, "/api/v1/drivers/me/availability", "{}", EnumSet.of(Role.DRIVER)),
            new Endpoint(HttpMethod.PUT, "/api/v1/drivers/me/location", "{}", EnumSet.of(Role.DRIVER)),
            new Endpoint(HttpMethod.GET, "/api/v1/drivers/me/offers/current", null, EnumSet.of(Role.DRIVER)),

            // 03 Đặt chuyến và 05 Vòng đời chuyến
            new Endpoint(HttpMethod.POST, "/api/v1/rides/estimate", "{}", EnumSet.of(Role.PASSENGER)),
            new Endpoint(HttpMethod.POST, "/api/v1/rides", "{}", EnumSet.of(Role.PASSENGER)),
            new Endpoint(HttpMethod.GET, "/api/v1/rides/current", null, EnumSet.of(Role.PASSENGER)),
            new Endpoint(HttpMethod.GET, "/api/v1/rides/history", null, EnumSet.of(Role.PASSENGER)),
            // Dùng vùng quá rộng để kiểm tra quyền mà không gọi dịch vụ HERE.
            new Endpoint(HttpMethod.GET, "/api/v1/traffic/flow?bbox=105,20,107,22", null, ANY_USER),
            new Endpoint(HttpMethod.GET, "/api/v1/rides/" + MISSING_ID, null, ANY_USER),
            new Endpoint(HttpMethod.GET, "/api/v1/rides/" + MISSING_ID + "/driver-location", null, ANY_USER),
            new Endpoint(HttpMethod.POST, "/api/v1/rides/" + MISSING_ID + "/cancel", "{}",
                    EnumSet.of(Role.PASSENGER)),
            new Endpoint(HttpMethod.POST, "/api/v1/rides/" + MISSING_ID + "/arrive", null, EnumSet.of(Role.DRIVER)),
            new Endpoint(HttpMethod.POST, "/api/v1/rides/" + MISSING_ID + "/start", null, EnumSet.of(Role.DRIVER)),
            new Endpoint(HttpMethod.POST, "/api/v1/rides/" + MISSING_ID + "/complete", null,
                    EnumSet.of(Role.DRIVER)),

            // 04 Dispatch
            new Endpoint(HttpMethod.POST, "/api/v1/rides/" + MISSING_ID + "/accept", null,
                    EnumSet.of(Role.DRIVER)),
            new Endpoint(HttpMethod.POST, "/api/v1/rides/" + MISSING_ID + "/reject", null,
                    EnumSet.of(Role.DRIVER)),

            // 07 Xe ghép
            new Endpoint(HttpMethod.GET, "/api/v1/carpool/trips/mine", null, EnumSet.of(Role.DRIVER)),
            new Endpoint(HttpMethod.GET, "/api/v1/carpool/bookings/mine", null, EnumSet.of(Role.PASSENGER)),
            new Endpoint(HttpMethod.GET, "/api/v1/carpool/trips/" + MISSING_ID + "/bookings", null, EnumSet.of(Role.DRIVER)),
            new Endpoint(HttpMethod.POST, "/api/v1/carpool/trips/" + MISSING_ID + "/start", null, EnumSet.of(Role.DRIVER)),
            new Endpoint(HttpMethod.POST, "/api/v1/carpool/trips/" + MISSING_ID + "/complete", null, EnumSet.of(Role.DRIVER)),
            new Endpoint(HttpMethod.POST, "/api/v1/carpool/bookings/" + MISSING_ID + "/pickup", null, EnumSet.of(Role.DRIVER)),
            new Endpoint(HttpMethod.POST, "/api/v1/carpool/trips", "{}", EnumSet.of(Role.DRIVER)),
            new Endpoint(HttpMethod.GET, "/api/v1/carpool/trips", null, ANY_USER),
            new Endpoint(HttpMethod.GET, "/api/v1/carpool/trips/" + MISSING_ID, null, ANY_USER),
            new Endpoint(HttpMethod.POST, "/api/v1/carpool/trips/" + MISSING_ID + "/bookings", "{}",
                    EnumSet.of(Role.PASSENGER)),

            // 08 Thông báo
            new Endpoint(HttpMethod.GET, "/api/v1/notifications", null, ANY_USER),
            new Endpoint(HttpMethod.GET, "/api/v1/notifications/unread-count", null, ANY_USER),
            new Endpoint(HttpMethod.PATCH, "/api/v1/notifications/" + MISSING_ID + "/read", null, ANY_USER),
            new Endpoint(HttpMethod.POST, "/api/v1/notifications/read-all", null, ANY_USER),
            new Endpoint(HttpMethod.PUT, "/api/v1/devices/fcm-token", "{}", ANY_USER),
            new Endpoint(HttpMethod.DELETE, "/api/v1/devices/fcm-token", "{}", ANY_USER));

    static Stream<Arguments> cases() {
        List<Arguments> cases = new ArrayList<>();
        for (Endpoint endpoint : ENDPOINTS) {
            cases.add(Arguments.of(endpoint, null));
            for (Role role : Role.values()) {
                cases.add(Arguments.of(endpoint, role));
            }
        }
        return cases.stream();
    }

    @ParameterizedTest(name = "{0} as {1}")
    @MethodSource("cases")
    void roleMatrix(Endpoint endpoint, Role role) throws Exception {
        TestUser caller = role == null ? null : createUser(role);
        MockHttpServletRequestBuilder req = request(endpoint.method(), endpoint.path());
        if (endpoint.body() != null) {
            req.contentType(MediaType.APPLICATION_JSON).content(endpoint.body());
        }

        MockHttpServletResponse response = mvc.perform(withAuth(req, caller)).andReturn().getResponse();
        String outcome = response.getStatus() + " " + response.getContentAsString();

        if (role == null) {
            assertThat(response.getStatus()).as(outcome).isEqualTo(401);
            assertThat(response.getContentAsString()).as(outcome).contains("\"code\":\"UNAUTHORIZED\"");
        } else if (endpoint.allowed().contains(role)) {
            assertThat(response.getStatus()).as(outcome).isNotIn(401, 403);
        } else {
            assertThat(response.getStatus()).as(outcome).isEqualTo(403);
            assertThat(response.getContentAsString()).as(outcome).contains("\"code\":\"FORBIDDEN\"");
        }
    }
}
