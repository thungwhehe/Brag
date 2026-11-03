package com.example.Brag.carpool;

import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.PositiveOrZero;
import java.time.Instant;

/** Body của POST /api/v1/carpool/trips (FR-18). Luật kiểm tra khớp mô tả Postman thư mục 07. */
public record CreateCarpoolTripRequest(
        @NotNull(message = "Điểm đi không được để trống")
        @Valid
        CarpoolLocationRequest origin,

        @NotNull(message = "Điểm đến không được để trống")
        @Valid
        CarpoolLocationRequest destination,

        @NotNull(message = "Giờ khởi hành không được để trống")
        @MinLeadTime(minutes = 30, message = "Giờ khởi hành phải sau hiện tại ít nhất 30 phút")
        Instant departureTime,

        @NotNull(message = "Số chỗ phải từ 1 đến 8")
        @Min(value = 1, message = "Số chỗ phải từ 1 đến 8")
        @Max(value = 8, message = "Số chỗ phải từ 1 đến 8")
        Integer totalSeats,

        @NotNull(message = "Giá mỗi chỗ không được để trống")
        @PositiveOrZero(message = "Giá mỗi chỗ không được âm")
        Long pricePerSeat) {
}
