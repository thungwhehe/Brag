package com.example.Brag.carpool;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.error.ErrorCodes;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class CarpoolTripService {

    private final CarpoolTripRepository trips;

    public CarpoolTripService(CarpoolTripRepository trips) {
        this.trips = trips;
    }

    /**
     * FR-18: tài xế đăng chuyến ghép. Chuyến mới ở trạng thái OPEN, còn đủ ghế.
     * Tài xế chưa được Admin duyệt không được đăng (409), cùng luật với bật online.
     * Giờ khởi hành (ít nhất 30 phút nữa) đã kiểm tra ở {@link CreateCarpoolTripRequest}.
     */
    @Transactional
    public CarpoolTripResponse createTrip(long driverId, CreateCarpoolTripRequest request) {
        CarpoolTripRepository.DriverSummaryProjection driver = trips.findDriverSummaryById(driverId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy hồ sơ tài xế"));
        if (!Boolean.TRUE.equals(driver.getApproved())) {
            throw ApiException.conflict(ErrorCodes.DRIVER_NOT_APPROVED, "Tài khoản tài xế chưa được duyệt");
        }

        CarpoolTrip trip = new CarpoolTrip(
                driverId,
                request.origin().text().trim(),
                request.origin().lat().doubleValue(),
                request.origin().lng().doubleValue(),
                request.destination().text().trim(),
                request.destination().lat().doubleValue(),
                request.destination().lng().doubleValue(),
                request.departureTime(),
                request.totalSeats().shortValue(),
                request.pricePerSeat());
        return CarpoolTripResponse.from(trips.save(trip), driver);
    }
}
