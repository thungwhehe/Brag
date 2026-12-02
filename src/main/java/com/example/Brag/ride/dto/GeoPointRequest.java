package com.example.Brag.ride.dto;

import jakarta.validation.constraints.DecimalMax;
import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

/** Một điểm đón hoặc điểm trả. Giới hạn tọa độ khớp ràng buộc ck_rides_pickup/ck_rides_dropoff. */
public record GeoPointRequest(
        @NotNull(message = "lat không được để trống")
        @DecimalMin(value = "-90.0", message = "lat phải nằm trong khoảng -90 đến 90")
        @DecimalMax(value = "90.0", message = "lat phải nằm trong khoảng -90 đến 90")
        Double lat,

        @NotNull(message = "lng không được để trống")
        @DecimalMin(value = "-180.0", message = "lng phải nằm trong khoảng -180 đến 180")
        @DecimalMax(value = "180.0", message = "lng phải nằm trong khoảng -180 đến 180")
        Double lng,

        @Size(max = 255, message = "address tối đa 255 ký tự")
        String address
) {
}
