package com.example.Brag.admin.dto;

import jakarta.validation.constraints.NotNull;

/** Body của PATCH /api/v1/admin/drivers/{id}/approval. approved = false để thu hồi duyệt. */
public record DriverApprovalRequest(
        @NotNull(message = "Thiếu trường approved") Boolean approved) {
}
