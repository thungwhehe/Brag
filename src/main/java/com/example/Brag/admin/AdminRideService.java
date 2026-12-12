package com.example.Brag.admin;

import com.example.Brag.admin.dto.AdminRideDetailResponse;
import com.example.Brag.admin.dto.AdminRideResponse;
import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.error.ErrorCodes;
import com.example.Brag.common.web.PageResponse;
import com.example.Brag.dispatch.RideStatus;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.List;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** Lịch sử chuyến cho Admin (UC-05, FR-16). */
@Service
public class AdminRideService {

    /** Ngày lọc from/to tính theo giờ Việt Nam (Postman 06), DB lưu UTC. */
    static final ZoneId VIETNAM = ZoneId.of("Asia/Ho_Chi_Minh");
    static final int MAX_PAGE_SIZE = 100;

    private final AdminRideQueryRepository rides;

    public AdminRideService(AdminRideQueryRepository rides) {
        this.rides = rides;
    }

    /**
     * Danh sách chuyến mới nhất trước. {@code from} và {@code to} là ngày theo giờ Việt Nam,
     * tính cả hai đầu: từ 00:00 ngày {@code from} đến hết ngày {@code to}.
     */
    @Transactional(readOnly = true)
    public PageResponse<AdminRideResponse> listRides(RideStatus status, LocalDate from, LocalDate to,
                                                     int page, int size) {
        if (from != null && to != null && from.isAfter(to)) {
            throw ApiException.badRequest(ErrorCodes.VALIDATION_ERROR, "Ngày bắt đầu phải trước hoặc bằng ngày kết thúc");
        }
        int safePage = Math.max(page, 0);
        int safeSize = Math.clamp(size, 1, MAX_PAGE_SIZE);
        Instant createdFrom = from == null ? null : from.atStartOfDay(VIETNAM).toInstant();
        Instant createdBefore = to == null ? null : to.plusDays(1).atStartOfDay(VIETNAM).toInstant();

        long total = rides.count(status, createdFrom, createdBefore);
        List<AdminRideResponse> content = total == 0 ? List.of()
                : rides.find(status, createdFrom, createdBefore, safeSize, (long) safePage * safeSize);
        int totalPages = (int) ((total + safeSize - 1) / safeSize);
        return new PageResponse<>(content, safePage, safeSize, total, totalPages);
    }

    /** Chi tiết chuyến kèm toàn bộ lời mời (dispatchAttempts) theo thứ tự mời. */
    @Transactional(readOnly = true)
    public AdminRideDetailResponse getRide(long rideId) {
        AdminRideResponse ride = rides.findById(rideId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy chuyến"));
        return new AdminRideDetailResponse(ride, rides.findDispatchAttempts(rideId));
    }
}
