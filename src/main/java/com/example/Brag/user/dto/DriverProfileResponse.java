package com.example.Brag.user.dto;

import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.User;
import com.example.Brag.user.VehicleType;
import java.time.Instant;

/**
 * Hồ sơ tài xế trả cho client. Dùng chung cho /users/me và các API Admin về tài xế (Postman thư mục 01, 06).
 *
 * @param location null khi tài xế chưa từng gửi vị trí
 */
public record DriverProfileResponse(
        Long userId,
        String email,
        String fullName,
        String phone,
        String vehiclePlate,
        VehicleType vehicleType,
        boolean approved,
        boolean online,
        boolean active,
        Location location,
        Long currentRideId) {

    public record Location(double lat, double lng, Instant updatedAt) {
    }

    public static DriverProfileResponse from(DriverProfile profile) {
        User user = profile.getUser();
        Location location = profile.getLat() == null || profile.getLng() == null
                ? null
                : new Location(profile.getLat(), profile.getLng(), profile.getLocationUpdatedAt());
        return new DriverProfileResponse(
                profile.getUserId(),
                user.getEmail(),
                user.getFullName(),
                user.getPhone(),
                profile.getVehiclePlate(),
                profile.getVehicleType(),
                profile.isApproved(),
                profile.isOnline(),
                user.isActive(),
                location,
                profile.getCurrentRideId());
    }
}
