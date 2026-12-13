package com.example.Brag.ride;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.example.Brag.user.VehicleType;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

class FareCalculatorTest {

    private PricingProperties pricingProperties;
    private FareCalculator fareCalculator;

    @BeforeEach
    void setUp() {
        pricingProperties = new PricingProperties();
        fareCalculator = new FareCalculator(pricingProperties);
    }

    // -----------------------------------------------------------------
    // Ca kiểm thử khớp Postman Collection (FR-04, FR-28)
    // -----------------------------------------------------------------

    @Test
    @DisplayName("CAR_4, 2.81 km, surge 1.0 => 38.000đ (khớp Postman contract)")
    void calculateFare_car4_standard_matchesPostman() {
        // (12.000 + 2.81 * 9.000) * 1.0 = 37.290đ -> làm tròn lên 38.000đ
        long fare = fareCalculator.calculateFare(VehicleType.CAR_4, 2.81, 1.0);
        assertThat(fare).isEqualTo(38_000L);
    }

    @Test
    @DisplayName("CAR_4, 2.81 km, surge 1.3 => 49.000đ (khớp Postman contract giờ cao điểm)")
    void calculateFare_car4_surge_matchesPostman() {
        // (12.000 + 2.81 * 9.000) * 1.3 = 37.290 * 1.3 = 48.477đ -> làm tròn lên 49.000đ
        long fare = fareCalculator.calculateFare(VehicleType.CAR_4, 2.81, 1.3);
        assertThat(fare).isEqualTo(49_000L);
    }

    // -----------------------------------------------------------------
    // Kiểm tra các loại xe khác (MOTORBIKE, CAR_7)
    // -----------------------------------------------------------------

    @Test
    @DisplayName("MOTORBIKE: giá mở cửa 10.000đ, 5.000đ/km, 2.81 km => 25.000đ")
    void calculateFare_motorbike() {
        // (10.000 + 2.81 * 5.000) * 1.0 = 24.050đ -> làm tròn lên 25.000đ
        long fare = fareCalculator.calculateFare(VehicleType.MOTORBIKE, 2.81, 1.0);
        assertThat(fare).isEqualTo(25_000L);
    }

    @Test
    @DisplayName("MOTORBIKE giờ cao điểm surge 1.3 => 32.000đ")
    void calculateFare_motorbike_surge() {
        // (10.000 + 2.81 * 5.000) * 1.3 = 24.050 * 1.3 = 31.265đ -> làm tròn lên 32.000đ
        long fare = fareCalculator.calculateFare(VehicleType.MOTORBIKE, 2.81, 1.3);
        assertThat(fare).isEqualTo(32_000L);
    }

    @Test
    @DisplayName("CAR_7: giá mở cửa 15.000đ, 11.000đ/km, 2.81 km => 46.000đ")
    void calculateFare_car7() {
        // (15.000 + 2.81 * 11.000) * 1.0 = 45.910đ -> làm tròn lên 46.000đ
        long fare = fareCalculator.calculateFare(VehicleType.CAR_7, 2.81, 1.0);
        assertThat(fare).isEqualTo(46_000L);
    }

    @Test
    @DisplayName("CAR_7 giờ cao điểm surge 1.3 => 60.000đ")
    void calculateFare_car7_surge() {
        // (15.000 + 2.81 * 11.000) * 1.3 = 45.910 * 1.3 = 59.683đ -> làm tròn lên 60.000đ
        long fare = fareCalculator.calculateFare(VehicleType.CAR_7, 2.81, 1.3);
        assertThat(fare).isEqualTo(60_000L);
    }

    // -----------------------------------------------------------------
    // Quy tắc làm tròn lên 1.000đ
    // -----------------------------------------------------------------

    @Test
    @DisplayName("Cước đã là bội số chính xác của 1.000đ thì giữ nguyên, không làm tròn tăng thêm")
    void calculateFare_exactMultipleOfThousand_doesNotIncrease() {
        // CAR_4: 12.000 + 2.0 * 9.000 = 30.000đ
        long fare = fareCalculator.calculateFare(VehicleType.CAR_4, 2.0, 1.0);
        assertThat(fare).isEqualTo(30_000L);
    }

    @Test
    @DisplayName("Quãng đường 0 km chỉ tính giá mở cửa")
    void calculateFare_zeroDistance_returnsBaseFare() {
        long fareCar4 = fareCalculator.calculateFare(VehicleType.CAR_4, 0.0);
        assertThat(fareCar4).isEqualTo(12_000L);

        long fareMotorbike = fareCalculator.calculateFare(VehicleType.MOTORBIKE, 0.0);
        assertThat(fareMotorbike).isEqualTo(10_000L);

        long fareCar7 = fareCalculator.calculateFare(VehicleType.CAR_7, 0.0);
        assertThat(fareCar7).isEqualTo(15_000L);
    }

    // -----------------------------------------------------------------
    // Thuật toán tính surge multiplier (FR-28)
    // -----------------------------------------------------------------

    @ParameterizedTest(name = "demand={0}, supply={1} => surge={2}")
    @CsvSource({
            "5,  10, 1.0",
            "10, 10, 1.0",
            "11, 10, 1.1",
            "16, 10, 1.3",
            "20, 10, 1.5",
            "30, 10, 2.0",
            "50, 10, 2.0",
            "0,  10, 1.0",
            "10, 0,  2.0"
    })
    @DisplayName("Kiểm tra công thức surge multiplier theo tỉ lệ demand / supply")
    void calculateSurgeMultiplier_scenarios(int demand, int supply, double expectedSurge) {
        double surge = fareCalculator.calculateSurgeMultiplier(demand, supply);
        assertThat(surge).isEqualTo(expectedSurge);
    }

    // -----------------------------------------------------------------
    // Phương thức estimate trả DTO hoàn chỉnh
    // -----------------------------------------------------------------

    @Test
    @DisplayName("estimate trả về đầy đủ các trường khớp JSON Postman")
    void estimate_returnsCompleteDto() {
        FareCalculator.FareEstimate estimate = fareCalculator.estimate(VehicleType.CAR_4, 2.81, 1.0);
        assertThat(estimate.distanceKm()).isEqualTo(2.81);
        assertThat(estimate.vehicleType()).isEqualTo(VehicleType.CAR_4);
        assertThat(estimate.baseFare()).isEqualTo(12_000L);
        assertThat(estimate.perKmRate()).isEqualTo(9_000L);
        assertThat(estimate.surgeMultiplier()).isEqualTo(1.0);
        assertThat(estimate.estimatedFare()).isEqualTo(38_000L);
        assertThat(estimate.currency()).isEqualTo("VND");
    }

    @Test
    @DisplayName("estimate không truyền surgeMultiplier thì sử dụng mặc định 1.0")
    void estimate_defaultSurge() {
        FareCalculator.FareEstimate estimate = fareCalculator.estimate(VehicleType.CAR_4, 2.81);
        assertThat(estimate.surgeMultiplier()).isEqualTo(1.0);
        assertThat(estimate.estimatedFare()).isEqualTo(38_000L);
    }

    // -----------------------------------------------------------------
    // Kiểm tra dữ liệu biên và ném ngoại lệ
    // -----------------------------------------------------------------

    @Test
    @DisplayName("Ném ngoại lệ khi khoảng cách âm")
    void calculateFare_negativeDistance_throwsException() {
        assertThatThrownBy(() -> fareCalculator.calculateFare(VehicleType.CAR_4, -1.0, 1.0))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining("Khoảng cách không được âm");
    }

    @Test
    @DisplayName("Ném ngoại lệ khi surgeMultiplier < 1.0 hoặc > 2.0")
    void calculateFare_invalidSurge_throwsException() {
        assertThatThrownBy(() -> fareCalculator.calculateFare(VehicleType.CAR_4, 2.0, 0.9))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining("surgeMultiplier phải từ 1.0 đến 2.0");

        assertThatThrownBy(() -> fareCalculator.calculateFare(VehicleType.CAR_4, 2.0, 2.1))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining("surgeMultiplier phải từ 1.0 đến 2.0");
    }

    @Test
    @DisplayName("Ném ngoại lệ khi loại xe null")
    void calculateFare_nullVehicleType_throwsException() {
        assertThatThrownBy(() -> fareCalculator.calculateFare(null, 2.0, 1.0))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining("Loại xe không được để trống");
    }
}
