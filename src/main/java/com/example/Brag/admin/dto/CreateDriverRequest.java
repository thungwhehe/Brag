package com.example.Brag.admin.dto;

import com.example.Brag.user.VehicleType;
import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

/** Body của POST /api/v1/admin/drivers (UC-03, FR-13). Luật tài khoản giống đăng ký hành khách. */
public record CreateDriverRequest(
        @NotBlank(message = "Email không được để trống")
        @Email(message = "Email không đúng định dạng")
        @Size(max = 255, message = "Email tối đa 255 ký tự")
        String email,

        @NotNull(message = "Mật khẩu phải từ 8 ký tự, có chữ và số")
        @Pattern(regexp = "^(?=.*[A-Za-z])(?=.*\\d).{8,64}$", message = "Mật khẩu phải từ 8 ký tự, có chữ và số")
        String password,

        @NotBlank(message = "Họ tên không được để trống")
        @Size(min = 2, max = 100, message = "Họ tên phải từ 2 đến 100 ký tự")
        String fullName,

        @NotNull(message = "Số điện thoại phải gồm 10 chữ số")
        @Pattern(regexp = "^0\\d{9}$", message = "Số điện thoại phải gồm 10 chữ số")
        String phone,

        @NotBlank(message = "Biển số không được để trống")
        @Size(max = 20, message = "Biển số tối đa 20 ký tự")
        String vehiclePlate,

        @NotNull(message = "Loại xe phải là MOTORBIKE, CAR_4 hoặc CAR_7")
        VehicleType vehicleType) {
}
