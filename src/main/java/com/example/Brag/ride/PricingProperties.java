package com.example.Brag.ride;

import com.example.Brag.user.VehicleType;
import java.util.EnumMap;
import java.util.Map;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.stereotype.Component;

/**
 * Cấu hình bảng giá cước cho các loại phương tiện (FR-04, FR-28).
 * Tiền tố cấu hình trong application.properties: brag.pricing
 */
@Component
@ConfigurationProperties(prefix = "brag.pricing")
public class PricingProperties {

    /**
     * Thông số giá cước cho một loại phương tiện.
     */
    public static class Rate {
        private long baseFare;
        private long perKmRate;

        public Rate() {}

        public Rate(long baseFare, long perKmRate) {
            this.baseFare = baseFare;
            this.perKmRate = perKmRate;
        }

        public long getBaseFare() {
            return baseFare;
        }

        public void setBaseFare(long baseFare) {
            this.baseFare = baseFare;
        }

        public long getPerKmRate() {
            return perKmRate;
        }

        public void setPerKmRate(long perKmRate) {
            this.perKmRate = perKmRate;
        }
    }

    private Map<VehicleType, Rate> rates = new EnumMap<>(VehicleType.class);

    public PricingProperties() {
        // Giá mặc định chuẩn theo yêu cầu dự án:
        // MOTORBIKE: 10.000đ mở cửa, 5.000đ/km
        // CAR_4:     12.000đ mở cửa, 9.000đ/km (khớp Postman 2.81 km = 38.000đ; hệ số 1.3 = 49.000đ)
        // CAR_7:     15.000đ mở cửa, 11.000đ/km
        rates.put(VehicleType.MOTORBIKE, new Rate(10_000L, 5_000L));
        rates.put(VehicleType.CAR_4, new Rate(12_000L, 9_000L));
        rates.put(VehicleType.CAR_7, new Rate(15_000L, 11_000L));
    }

    public Map<VehicleType, Rate> getRates() {
        return rates;
    }

    public void setRates(Map<VehicleType, Rate> rates) {
        this.rates = rates;
    }

    public Rate getRate(VehicleType vehicleType) {
        if (vehicleType == null) {
            throw new IllegalArgumentException("Loại xe không được để trống");
        }
        Rate rate = rates.get(vehicleType);
        if (rate == null) {
            throw new IllegalArgumentException("Chưa cấu hình bảng giá cho loại xe: " + vehicleType);
        }
        return rate;
    }
}
