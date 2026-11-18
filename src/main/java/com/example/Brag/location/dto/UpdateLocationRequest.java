package com.example.Brag.location.dto;

import jakarta.validation.constraints.DecimalMax;
import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.NotNull;

/**
 * Body của {@code PUT /api/v1/drivers/me/location} (Postman thư mục 02, UC-09).
 * Giới hạn tọa độ khớp ràng buộc ck_driver_lat, ck_driver_lng trong CSDL.
 */
public record UpdateLocationRequest(
        @NotNull(message = "lat không được để trống")
        @DecimalMin(value = "-90.0", message = "lat phải nằm trong khoảng -90 đến 90")
        @DecimalMax(value = "90.0", message = "lat phải nằm trong khoảng -90 đến 90")
        Double lat,

        @NotNull(message = "lng không được để trống")
        @DecimalMin(value = "-180.0", message = "lng phải nằm trong khoảng -180 đến 180")
        @DecimalMax(value = "180.0", message = "lng phải nằm trong khoảng -180 đến 180")
        Double lng
) {
}
