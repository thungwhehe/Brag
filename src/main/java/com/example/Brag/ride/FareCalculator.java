package com.example.Brag.ride;

import com.example.Brag.user.VehicleType;
import java.math.BigDecimal;
import java.math.RoundingMode;
import org.springframework.stereotype.Component;

/**
 * Bộ tính giá cước và hệ số giá cao điểm (FR-04, FR-28).
 * Công thức: Cước = làm tròn lên 1.000đ của (giá mở cửa + km × đơn giá) × hệ số.
 */
@Component
public class FareCalculator {

    public static final String CURRENCY_VND = "VND";
    public static final double DEFAULT_SURGE_MULTIPLIER = 1.0;
    public static final double MAX_SURGE_MULTIPLIER = 2.0;

    private final PricingProperties pricingProperties;

    public FareCalculator(PricingProperties pricingProperties) {
        this.pricingProperties = pricingProperties;
    }

    /**
     * DTO kết quả ước tính cước chuyến đi, khớp response của POST /api/v1/rides/estimate.
     */
    public record FareEstimate(
            double distanceKm,
            VehicleType vehicleType,
            long baseFare,
            long perKmRate,
            double surgeMultiplier,
            long estimatedFare,
            String currency,
            String routeId
    ) {
        public FareEstimate(double distanceKm, VehicleType vehicleType, long baseFare, long perKmRate,
                            double surgeMultiplier, long estimatedFare, String currency) {
            this(distanceKm, vehicleType, baseFare, perKmRate, surgeMultiplier, estimatedFare, currency, null);
        }

        public FareEstimate withRoute(String id) {
            return new FareEstimate(distanceKm, vehicleType, baseFare, perKmRate, surgeMultiplier,
                    estimatedFare, currency, id);
        }
    }

    /**
     * Tính cước chuyến xe dựa trên loại xe, quãng đường và hệ số cao điểm.
     * Cước = làm tròn lên 1.000đ của (giá mở cửa + km × đơn giá) × hệ số.
     *
     * @param vehicleType Loại xe (MOTORBIKE, CAR_4, CAR_7)
     * @param distanceKm Khoảng cách di chuyển tính bằng km (>= 0)
     * @param surgeMultiplier Hệ số giá cao điểm (từ 1.0 đến 2.0)
     * @return Tiền cước đã làm tròn lên 1.000đ (VND)
     */
    public long calculateFare(VehicleType vehicleType, double distanceKm, double surgeMultiplier) {
        if (distanceKm < 0) {
            throw new IllegalArgumentException("Khoảng cách không được âm: " + distanceKm);
        }
        if (surgeMultiplier < 1.0 || surgeMultiplier > MAX_SURGE_MULTIPLIER) {
            throw new IllegalArgumentException("Hệ số surgeMultiplier phải từ 1.0 đến 2.0: " + surgeMultiplier);
        }

        PricingProperties.Rate rate = pricingProperties.getRate(vehicleType);
        BigDecimal baseFare = BigDecimal.valueOf(rate.getBaseFare());
        BigDecimal perKmRate = BigDecimal.valueOf(rate.getPerKmRate());
        BigDecimal distance = BigDecimal.valueOf(distanceKm);

        // Chi phí gốc = giá mở cửa + km * đơn giá
        BigDecimal tripCost = baseFare.add(distance.multiply(perKmRate));

        // Nhân hệ số cao điểm
        BigDecimal totalWithSurge = tripCost.multiply(BigDecimal.valueOf(surgeMultiplier));

        // Làm tròn lên 1.000đ gần nhất (RoundingMode.CEILING)
        BigDecimal thousand = BigDecimal.valueOf(1000L);
        BigDecimal roundedThousands = totalWithSurge.divide(thousand, 0, RoundingMode.CEILING);
        return roundedThousands.multiply(thousand).longValue();
    }

    /**
     * Tính cước chuyến xe với hệ số mặc định 1.0.
     */
    public long calculateFare(VehicleType vehicleType, double distanceKm) {
        return calculateFare(vehicleType, distanceKm, DEFAULT_SURGE_MULTIPLIER);
    }

    /**
     * Ước tính đầy đủ thông tin cước cho API /api/v1/rides/estimate.
     */
    public FareEstimate estimate(VehicleType vehicleType, double distanceKm, double surgeMultiplier) {
        PricingProperties.Rate rate = pricingProperties.getRate(vehicleType);
        long fare = calculateFare(vehicleType, distanceKm, surgeMultiplier);
        return new FareEstimate(
                distanceKm,
                vehicleType,
                rate.getBaseFare(),
                rate.getPerKmRate(),
                surgeMultiplier,
                fare,
                CURRENCY_VND
        );
    }

    /**
     * Ước tính cước với hệ số mặc định 1.0.
     */
    public FareEstimate estimate(VehicleType vehicleType, double distanceKm) {
        return estimate(vehicleType, distanceKm, DEFAULT_SURGE_MULTIPLIER);
    }

    /**
     * Tính hệ số cao điểm (Surge Multiplier) theo quy chuẩn FR-28:
     * surgeMultiplier: 1.0 khi demand/supply <= 1;
     * ngược lại: 1 + 0.5 * (r - 1), làm tròn 0.1, tối đa 2.0.
     *
     * @param demand Số lượng yêu cầu đặt chuyến đang tìm xe
     * @param supply Số lượng tài xế online sẵn sàng nhận cuốc
     * @return Hệ số giá cao điểm (từ 1.0 đến 2.0)
     */
    public double calculateSurgeMultiplier(int demand, int supply) {
        if (demand <= 0) {
            return DEFAULT_SURGE_MULTIPLIER;
        }
        if (supply <= 0) {
            return MAX_SURGE_MULTIPLIER;
        }

        double ratio = (double) demand / supply;
        if (ratio <= 1.0) {
            return DEFAULT_SURGE_MULTIPLIER;
        }

        double rawSurge = 1.0 + 0.5 * (ratio - 1.0);
        // Làm tròn 0.1
        double roundedSurge = Math.round(rawSurge * 10.0) / 10.0;
        return Math.min(MAX_SURGE_MULTIPLIER, Math.max(DEFAULT_SURGE_MULTIPLIER, roundedSurge));
    }
}
