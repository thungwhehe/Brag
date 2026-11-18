package com.example.Brag.admin;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.error.ErrorCodes;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.DriverProfileRepository;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import com.example.Brag.user.dto.DriverProfileResponse;
import com.example.Brag.user.dto.UserResponse;
import java.util.Objects;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** Quản lý tài khoản cho Admin (UC-04, FR-14). */
@Service
public class AdminUserService {

    private final UserRepository userRepository;
    private final DriverProfileRepository driverProfileRepository;

    public AdminUserService(UserRepository userRepository, DriverProfileRepository driverProfileRepository) {
        this.userRepository = userRepository;
        this.driverProfileRepository = driverProfileRepository;
    }

    /**
     * Khóa hoặc mở khóa tài khoản. Token cũ của người bị khóa bị từ chối ngay ở request kế tiếp,
     * vì JwtAuthFilter đọc is_active từ DB mỗi lần.
     * <ul>
     *   <li>Admin không tự khóa chính mình: 403 FORBIDDEN.</li>
     *   <li>Tài xế đang có chuyến chưa kết thúc: 409 USER_HAS_ACTIVE_RIDE.</li>
     *   <li>Khóa tài xế thì chuyển luôn sang offline để không nhận thêm lời mời.</li>
     * </ul>
     */
    @Transactional
    public UserResponse updateStatus(Long adminId, Long userId, boolean active) {
        User user = userRepository.findById(userId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy tài khoản"));
        if (!active && Objects.equals(adminId, userId)) {
            throw ApiException.forbidden("Không thể tự khóa tài khoản của mình");
        }

        DriverProfile profile = null;
        if (user.getRole() == Role.DRIVER) {
            // Khóa dòng hồ sơ trước khi kiểm tra chuyến, để tài xế không nhận cuốc chen vào giữa
            profile = driverProfileRepository.findByIdForUpdate(userId).orElse(null);
            if (!active) {
                if (driverProfileRepository.hasActiveRide(userId)) {
                    throw ApiException.conflict(ErrorCodes.USER_HAS_ACTIVE_RIDE,
                            "Người dùng đang có chuyến chưa kết thúc");
                }
                if (profile != null) {
                    profile.setOnline(false);
                }
            }
        }

        user.setActive(active);
        return UserResponse.from(user, profile == null ? null : DriverProfileResponse.from(profile));
    }
}
