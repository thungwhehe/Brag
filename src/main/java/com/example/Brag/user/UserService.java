package com.example.Brag.user;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.user.dto.DriverProfileResponse;
import com.example.Brag.user.dto.UserResponse;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class UserService {

    private final UserRepository userRepository;
    private final DriverProfileRepository driverProfileRepository;

    public UserService(UserRepository userRepository, DriverProfileRepository driverProfileRepository) {
        this.userRepository = userRepository;
        this.driverProfileRepository = driverProfileRepository;
    }

    /** GET /api/v1/users/me: tài xế có thêm driverProfile. */
    @Transactional(readOnly = true)
    public UserResponse getMe(Long userId) {
        User user = userRepository.findById(userId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy tài khoản"));
        if (user.getRole() != Role.DRIVER) {
            return UserResponse.from(user);
        }
        DriverProfileResponse profile = driverProfileRepository.findById(userId)
                .map(DriverProfileResponse::from)
                .orElse(null);
        return UserResponse.from(user, profile);
    }
}
