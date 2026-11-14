package com.example.Brag.location;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.DriverProfileRepository;
import java.time.Instant;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** Cập nhật vị trí GPS định kỳ của tài xế (UC-09, FR-09). */
@Service
public class LocationService {

    private final DriverProfileRepository driverProfileRepository;

    public LocationService(DriverProfileRepository driverProfileRepository) {
        this.driverProfileRepository = driverProfileRepository;
    }

    /** Ghi tọa độ mới nhất vào driver_profiles; giới hạn tần suất (NFR-08) làm ở tuần 6. */
    @Transactional
    public void updateLocation(Long driverId, double lat, double lng) {
        DriverProfile profile = driverProfileRepository.findById(driverId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy hồ sơ tài xế"));
        profile.setLat(lat);
        profile.setLng(lng);
        profile.setLocationUpdatedAt(Instant.now());
    }
}
