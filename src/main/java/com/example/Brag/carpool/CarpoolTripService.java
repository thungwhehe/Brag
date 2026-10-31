package com.example.Brag.carpool;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.error.ErrorCodes;
import java.time.Duration;
import java.time.Instant;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class CarpoolTripService {

    private final CarpoolTripRepository trips;

    public CarpoolTripService(CarpoolTripRepository trips) {
        this.trips = trips;
    }

    @Transactional
    public CarpoolTripResponse createTrip(long driverId, CreateCarpoolTripRequest request) {
        if (!request.departureTime().isAfter(Instant.now().plus(Duration.ofMinutes(30)))) {
            throw ApiException.badRequest(ErrorCodes.VALIDATION_ERROR,
                    "Giờ khởi hành phải sau hiện tại ít nhất 30 phút");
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
        CarpoolTrip savedTrip = trips.save(trip);
        CarpoolTripRepository.DriverSummaryProjection driver = trips.findDriverSummaryById(driverId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy hồ sơ tài xế"));
        return CarpoolTripResponse.from(savedTrip, driver);
    }
}
