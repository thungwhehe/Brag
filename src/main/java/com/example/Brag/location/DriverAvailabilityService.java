package com.example.Brag.location;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.error.ErrorCodes;
import com.example.Brag.location.dto.DriverAvailabilityResponse;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.DriverProfileRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * UC-08: tài xế bật/tắt trạng thái Sẵn sàng nhận cuốc.
 *
 * <p>Chưa được duyệt thì không được online; đang có chuyến thì không được tắt.
 * Hai ràng buộc trùng với ck_driver_online_requires_approval và cách Dispatch chọn ứng viên.
 */
@Service
public class DriverAvailabilityService {

    private final DriverProfileRepository driverProfileRepository;

    public DriverAvailabilityService(DriverProfileRepository driverProfileRepository) {
        this.driverProfileRepository = driverProfileRepository;
    }

    @Transactional
    public DriverAvailabilityResponse setAvailability(Long driverId, boolean online) {
        DriverProfile profile = driverProfileRepository.findByIdForUpdate(driverId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy hồ sơ tài xế"));

        if (online && !profile.isApproved()) {
            throw ApiException.conflict(ErrorCodes.DRIVER_NOT_APPROVED,
                    "Tài khoản tài xế chưa được duyệt");
        }
        if (!online && driverProfileRepository.hasActiveRide(driverId)) {
            throw ApiException.conflict(ErrorCodes.USER_HAS_ACTIVE_RIDE,
                    "Không thể tắt khi đang có chuyến");
        }

        profile.setOnline(online);
        DriverProfile saved = driverProfileRepository.saveAndFlush(profile);
        return new DriverAvailabilityResponse(saved.isOnline(), saved.getUpdatedAt());
    }
}
