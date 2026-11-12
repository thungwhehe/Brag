package com.example.Brag.admin.dto;

import jakarta.validation.constraints.NotNull;

/** Body của PATCH /api/v1/admin/users/{id}/status. active = false để khóa, true để mở khóa. */
public record UpdateUserStatusRequest(
        @NotNull(message = "Thiếu trường active") Boolean active) {
}
