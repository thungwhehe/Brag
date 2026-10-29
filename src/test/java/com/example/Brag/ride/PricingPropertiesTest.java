package com.example.Brag.ride;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.example.Brag.user.VehicleType;
import java.util.EnumMap;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

class PricingPropertiesTest {

    @Test
    @DisplayName("Giá trị mặc định cho 3 loại phương tiện")
    void defaultRates_areConfigured() {
        PricingProperties properties = new PricingProperties();

        PricingProperties.Rate motorbike = properties.getRate(VehicleType.MOTORBIKE);
        assertThat(motorbike.getBaseFare()).isEqualTo(10_000L);
        assertThat(motorbike.getPerKmRate()).isEqualTo(5_000L);

        PricingProperties.Rate car4 = properties.getRate(VehicleType.CAR_4);
        assertThat(car4.getBaseFare()).isEqualTo(12_000L);
        assertThat(car4.getPerKmRate()).isEqualTo(9_000L);

        PricingProperties.Rate car7 = properties.getRate(VehicleType.CAR_7);
        assertThat(car7.getBaseFare()).isEqualTo(15_000L);
        assertThat(car7.getPerKmRate()).isEqualTo(11_000L);
    }

    @Test
    @DisplayName("Cho phép cập nhật bảng giá qua setters (dùng cho Spring Boot config binding)")
    void setters_workProperly() {
        PricingProperties properties = new PricingProperties();
        Map<VehicleType, PricingProperties.Rate> newRates = new EnumMap<>(VehicleType.class);

        PricingProperties.Rate customRate = new PricingProperties.Rate();
        customRate.setBaseFare(14_000L);
        customRate.setPerKmRate(10_000L);
        newRates.put(VehicleType.CAR_4, customRate);

        properties.setRates(newRates);

        assertThat(properties.getRates()).isEqualTo(newRates);
        assertThat(properties.getRate(VehicleType.CAR_4).getBaseFare()).isEqualTo(14_000L);
        assertThat(properties.getRate(VehicleType.CAR_4).getPerKmRate()).isEqualTo(10_000L);
    }

    @Test
    @DisplayName("Ném ngoại lệ khi loại xe không tồn tại trong cấu hình")
    void getRate_notFound_throwsException() {
        PricingProperties properties = new PricingProperties();
        properties.setRates(new EnumMap<>(VehicleType.class));

        assertThatThrownBy(() -> properties.getRate(VehicleType.CAR_4))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining("Chưa cấu hình bảng giá");
    }

    @Test
    @DisplayName("Ném ngoại lệ khi truyền loại xe null")
    void getRate_nullVehicleType_throwsException() {
        PricingProperties properties = new PricingProperties();

        assertThatThrownBy(() -> properties.getRate(null))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining("Loại xe không được để trống");
    }
}
