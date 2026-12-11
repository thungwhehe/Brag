package com.example.Brag.support;

import com.example.Brag.auth.security.JwtService;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.DriverProfileRepository;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import com.example.Brag.user.VehicleType;
import java.util.concurrent.atomic.AtomicLong;
import org.junit.jupiter.api.Tag;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.http.HttpHeaders;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

/**
 * Lớp cha cho integration test của cả nhóm: Spring Boot đầy đủ + MockMvc + PostgreSQL 16 (Testcontainers).
 * Chạy bằng {@code ./gradlew integrationTest}, chỉ cần Docker đang chạy.
 *
 * <pre>{@code
 * class RideIT extends IntegrationTestBase {
 *     @Test
 *     void passengerBooksRide() throws Exception {
 *         TestUser khach = createPassenger();
 *         TestUser taiXe = createDriver(VehicleType.MOTORBIKE);   // đã duyệt
 *         mvc.perform(withAuth(post("/api/v1/rides"), khach)...)
 *     }
 * }
 * }</pre>
 *
 * Các test dùng chung một DB trong suốt lần chạy và không rollback, nên mỗi test tự tạo dữ liệu
 * của mình bằng các helper dưới đây (email, biển số luôn khác nhau), không dựa vào dữ liệu seed.
 */
@Tag("integration")
@SpringBootTest
@AutoConfigureMockMvc
@Import(PostgresContainerConfig.class)
// Nhắc chuyến ghép chạy theo giờ thật sẽ chen thông báo vào dữ liệu test; test gọi DepartureReminderService trực tiếp
@TestPropertySource(properties = "brag.notification.departure-reminder.enabled=false")
public abstract class IntegrationTestBase {

    /** Mật khẩu của mọi tài khoản tạo bằng helper (giống seed), dùng được để gọi /auth/login thật. */
    public static final String PASSWORD = "Brag@123";

    // Mỗi lần chạy có DB container mới nên chỉ cần không trùng trong lần chạy; bắt đầu từ 6 chữ số
    private static final AtomicLong SEQ = new AtomicLong(100_000);

    @Autowired
    protected MockMvc mvc;

    @Autowired
    protected JwtService jwtService;

    @Autowired
    protected UserRepository userRepository;

    @Autowired
    protected DriverProfileRepository driverProfileRepository;

    @Autowired
    protected PasswordEncoder passwordEncoder;

    private String passwordHash;

    /** Tài khoản tạo sẵn cho test: {@code bearer} là giá trị header Authorization ("Bearer ..."). */
    public record TestUser(Long id, String email, Role role, String bearer) {
    }

    protected TestUser createAdmin() {
        return createUser(Role.ADMIN);
    }

    protected TestUser createPassenger() {
        return createUser(Role.PASSENGER);
    }

    /** Tài xế đã duyệt, CAR_4, offline. */
    protected TestUser createDriver() {
        return createDriver(VehicleType.CAR_4, true);
    }

    /** Tài xế đã duyệt, offline. */
    protected TestUser createDriver(VehicleType vehicleType) {
        return createDriver(vehicleType, true);
    }

    /** Tài xế chưa duyệt, CAR_4. */
    protected TestUser createUnapprovedDriver() {
        return createDriver(VehicleType.CAR_4, false);
    }

    protected TestUser createDriver(VehicleType vehicleType, boolean approved) {
        User user = saveUser(Role.DRIVER);
        DriverProfile profile = new DriverProfile(user, uniquePlate(), vehicleType);
        profile.setApproved(approved);
        driverProfileRepository.save(profile);
        return toTestUser(user);
    }

    /** Tạo user (mật khẩu {@link #PASSWORD}) và phát JWT như khi đăng nhập. */
    protected TestUser createUser(Role role) {
        return toTestUser(saveUser(role));
    }

    private User saveUser(Role role) {
        String email = uniqueEmail(role.name().toLowerCase());
        return userRepository.save(new User(email, passwordHash(), "Test " + role.name(), "0900000000", role));
    }

    private TestUser toTestUser(User user) {
        return new TestUser(user.getId(), user.getEmail(), user.getRole(),
                "Bearer " + jwtService.issue(user.getId(), user.getRole()));
    }

    /** Gắn header Authorization của {@code user} vào request; {@code user == null} thì gửi không token. */
    protected static MockHttpServletRequestBuilder withAuth(MockHttpServletRequestBuilder request, TestUser user) {
        return user == null ? request : request.header(HttpHeaders.AUTHORIZATION, user.bearer());
    }

    /** Chuỗi số (ít nhất 6 chữ số) không trùng trong lần chạy, để test tự ghép email, biển số riêng. */
    protected static String uniqueSuffix() {
        return String.valueOf(SEQ.incrementAndGet());
    }

    /** Email không trùng, ví dụ {@code it-passenger-100001@brag.test}. */
    protected static String uniqueEmail(String prefix) {
        return "it-" + prefix + "-" + uniqueSuffix() + "@brag.test";
    }

    /** Biển số không trùng (sau chuẩn hóa), tối đa 20 ký tự, ví dụ {@code IT-100002}. */
    protected static String uniquePlate() {
        return "IT-" + uniqueSuffix();
    }

    private String passwordHash() {
        if (passwordHash == null) {
            passwordHash = passwordEncoder.encode(PASSWORD);
        }
        return passwordHash;
    }
}
