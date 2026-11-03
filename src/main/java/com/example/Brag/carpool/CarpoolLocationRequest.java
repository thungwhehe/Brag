package com.example.Brag.carpool;

import jakarta.validation.constraints.DecimalMax;
import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.math.BigDecimal;

/** Một địa điểm trong chuyến ghép: tên hiển thị và tọa độ (khớp ck_trip_origin, ck_trip_dest trong V1). */
public record CarpoolLocationRequest(
        @NotBlank(message = "Tên địa điểm không được để trống")
        @Size(max = 255, message = "Tên địa điểm tối đa 255 ký tự")
        String text,

        @NotNull(message = "Vĩ độ phải nằm trong khoảng -90 đến 90")
        @DecimalMin(value = "-90.0", message = "Vĩ độ phải nằm trong khoảng -90 đến 90")
        @DecimalMax(value = "90.0", message = "Vĩ độ phải nằm trong khoảng -90 đến 90")
        BigDecimal lat,

        @NotNull(message = "Kinh độ phải nằm trong khoảng -180 đến 180")
        @DecimalMin(value = "-180.0", message = "Kinh độ phải nằm trong khoảng -180 đến 180")
        @DecimalMax(value = "180.0", message = "Kinh độ phải nằm trong khoảng -180 đến 180")
        BigDecimal lng) {
}
