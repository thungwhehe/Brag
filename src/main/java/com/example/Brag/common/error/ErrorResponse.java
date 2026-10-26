package com.example.Brag.common.error;

import java.time.Instant;
import java.util.List;

/**
 * Định dạng lỗi chung của mọi API (xem mô tả Postman Collection).
 *
 * <pre>
 * {"timestamp": "...", "status": 409, "code": "ACTIVE_RIDE_EXISTS",
 *  "message": "...", "path": "/api/v1/rides", "details": []}
 * </pre>
 *
 * @param details chỉ có phần tử khi code = VALIDATION_ERROR
 */
public record ErrorResponse(
        Instant timestamp,
        int status,
        String code,
        String message,
        String path,
        List<FieldViolation> details) {

    public record FieldViolation(String field, String message) {
    }
}
