package com.example.Brag.auth.security;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.auth.AuthController;
import com.example.Brag.auth.AuthService;
import com.example.Brag.auth.dto.LoginResponse;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.UserController;
import com.example.Brag.user.UserRepository;
import com.example.Brag.user.UserService;
import com.example.Brag.user.dto.UserResponse;
import java.time.Instant;
import java.util.Optional;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;

/**
 * Kiểm tra quy tắc phân quyền và định dạng lỗi 401/403 qua HTTP thật (MockMvc), không cần CSDL.
 * Repository và Service được mock; JwtService, SecurityConfig, SecurityErrorWriter là bản thật.
 */
@WebMvcTest(controllers = {AuthController.class, UserController.class})
@Import({SecurityConfig.class, JwtService.class, SecurityErrorWriter.class})
class SecurityConfigTest {

    @Autowired
    private MockMvc mvc;

    @Autowired
    private JwtService jwtService;

    @MockitoBean
    private UserRepository userRepository;

    @MockitoBean
    private AuthService authService;

    @MockitoBean
    private UserService userService;

    @Test
    void me_withoutToken_returns401Unauthorized() throws Exception {
        mvc.perform(get("/api/v1/users/me"))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("UNAUTHORIZED"))
                .andExpect(jsonPath("$.status").value(401))
                .andExpect(jsonPath("$.path").value("/api/v1/users/me"));
    }

    @Test
    void me_withInvalidToken_returns401Unauthorized() throws Exception {
        mvc.perform(get("/api/v1/users/me").header(HttpHeaders.AUTHORIZATION, "Bearer abc.def.ghi"))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("UNAUTHORIZED"));
    }

    @Test
    void me_withValidToken_returnsCurrentUser() throws Exception {
        givenUser(2L, Role.PASSENGER, true);
        when(userService.getMe(2L)).thenReturn(new UserResponse(2L, "khach1@brag.local", "Nguyễn Văn Khách",
                "0900000002", Role.PASSENGER, true, Instant.parse("2026-10-19T08:00:00Z"), null));

        mvc.perform(get("/api/v1/users/me").header(HttpHeaders.AUTHORIZATION, bearer(2L, Role.PASSENGER)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(2))
                .andExpect(jsonPath("$.createdAt").value("2026-10-19T08:00:00Z"))
                .andExpect(jsonPath("$.driverProfile").doesNotExist());
    }

    @Test
    void lockedAccount_withOldToken_returns403AccountLocked() throws Exception {
        givenUser(3L, Role.PASSENGER, false);

        mvc.perform(get("/api/v1/users/me").header(HttpHeaders.AUTHORIZATION, bearer(3L, Role.PASSENGER)))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("ACCOUNT_LOCKED"));
    }

    @Test
    void passenger_callingAdminApi_returns403Forbidden() throws Exception {
        givenUser(2L, Role.PASSENGER, true);

        mvc.perform(get("/api/v1/admin/drivers").header(HttpHeaders.AUTHORIZATION, bearer(2L, Role.PASSENGER)))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("FORBIDDEN"))
                .andExpect(jsonPath("$.path").value("/api/v1/admin/drivers"));
    }

    @Test
    void admin_passesAdminRule() throws Exception {
        givenUser(1L, Role.ADMIN, true);

        // Chưa có AdminController trong nhánh này: qua được lớp phân quyền thì nhận 404 chứ không phải 403
        mvc.perform(get("/api/v1/admin/drivers").header(HttpHeaders.AUTHORIZATION, bearer(1L, Role.ADMIN)))
                .andExpect(status().isNotFound());
    }

    @Test
    void roleIsReadFromDatabase_notFromToken() throws Exception {
        // Token ghi ADMIN nhưng trong DB user là PASSENGER: không được vào API Admin
        givenUser(2L, Role.PASSENGER, true);

        mvc.perform(get("/api/v1/admin/drivers").header(HttpHeaders.AUTHORIZATION, bearer(2L, Role.ADMIN)))
                .andExpect(status().isForbidden());
    }

    @Test
    void login_isPublic() throws Exception {
        when(authService.login(any())).thenReturn(new LoginResponse("token", "Bearer", 86_400,
                new LoginResponse.LoginUser(1L, "admin@brag.local", "Quản trị viên", Role.ADMIN)));

        mvc.perform(post("/api/v1/auth/login").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"email\":\"admin@brag.local\",\"password\":\"Brag@123\"}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.tokenType").value("Bearer"))
                .andExpect(jsonPath("$.expiresIn").value(86400));
    }

    @Test
    void register_invalidBody_returns400WithFieldDetails() throws Exception {
        mvc.perform(post("/api/v1/auth/register").contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"email":"moi@brag.local","password":"abc","fullName":"Khách Mới","phone":"12345"}
                                """))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"))
                .andExpect(jsonPath("$.details.length()").value(2));
    }

    private void givenUser(Long id, Role role, boolean active) {
        User user = new User("u" + id + "@brag.local", "hash", "Người dùng " + id, "0900000000", role);
        user.setId(id);
        user.setActive(active);
        when(userRepository.findById(id)).thenReturn(Optional.of(user));
    }

    private String bearer(Long userId, Role role) {
        return "Bearer " + jwtService.issue(userId, role);
    }
}
