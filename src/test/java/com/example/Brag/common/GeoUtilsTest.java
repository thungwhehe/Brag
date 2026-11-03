package com.example.Brag.common;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

class GeoUtilsTest {

    // Tọa độ điểm đón chuẩn: Cổng Đại học Bách khoa Hà Nội
    private static final double DHBK_LAT = 21.00500;
    private static final double DHBK_LNG = 105.84300;

    // Tọa độ tài xế trong db/seed/seed_dev.sql
    private static final double TAIXE1_LAT = 21.02299;
    private static final double TAIXE1_LNG = 105.84300;

    private static final double TAIXE6_LAT = 20.93305;
    private static final double TAIXE6_LNG = 105.84300;

    @Test
    @DisplayName("Cổng ĐHBK tới taixe1 = 2,00 km")
    void haversineKm_dhbkToTaixe1_is2Km() {
        double distance = GeoUtils.haversineKm(DHBK_LAT, DHBK_LNG, TAIXE1_LAT, TAIXE1_LNG);
        assertThat(distance).isEqualTo(2.00);
    }

    @Test
    @DisplayName("Cổng ĐHBK tới taixe6 = 8,00 km")
    void haversineKm_dhbkToTaixe6_is8Km() {
        double distance = GeoUtils.haversineKm(DHBK_LAT, DHBK_LNG, TAIXE6_LAT, TAIXE6_LNG);
        assertThat(distance).isEqualTo(8.00);
    }

    @Test
    @DisplayName("Hai điểm trùng nhau trả về 0 km")
    void haversineKm_coincidentPoints_isZero() {
        double distance = GeoUtils.haversineKm(DHBK_LAT, DHBK_LNG, DHBK_LAT, DHBK_LNG);
        assertThat(distance).isEqualTo(0.0);
    }

    @ParameterizedTest(name = "Khoảng cách tới {0} là {3} km")
    @CsvSource({
            "taixe1 (2 km Bắc),  21.02299, 105.84300, 2.00",
            "taixe2 (2 km Đông), 21.00500, 105.86227, 2.00",
            "taixe3 (4 km Bắc),  21.04097, 105.84300, 4.00",
            "taixe4 (4 km Nam),  20.96903, 105.84300, 4.00",
            "taixe5 (6 km Tây),  21.00500, 105.78520, 6.00",
            "taixe6 (8 km Nam),  20.93305, 105.84300, 8.00"
    })
    @DisplayName("Kiểm tra khoảng cách toàn bộ 6 tài xế mẫu trong seed_dev.sql")
    void haversineKm_allSeedDrivers_matchDistance(String name, double lat, double lng, double expectedKm) {
        double distance = GeoUtils.haversineKm(DHBK_LAT, DHBK_LNG, lat, lng);
        assertThat(distance).isEqualTo(expectedKm);
    }

    @Test
    @DisplayName("Tuyến mẫu trong Postman: ĐHBK (21.005, 105.843) -> Hồ Hoàn Kiếm (21.0288, 105.8522) = 2,81 km")
    void haversineKm_postmanSampleRoute_is2Point81Km() {
        double distance = GeoUtils.haversineKm(21.005, 105.843, 21.0288, 105.8522);
        assertThat(distance).isEqualTo(2.81);
    }

    @Test
    @DisplayName("Tính đối xứng: haversine(A, B) == haversine(B, A)")
    void haversineKm_isSymmetric() {
        double d1 = GeoUtils.haversineKm(DHBK_LAT, DHBK_LNG, TAIXE1_LAT, TAIXE1_LNG);
        double d2 = GeoUtils.haversineKm(TAIXE1_LAT, TAIXE1_LNG, DHBK_LAT, DHBK_LNG);
        assertThat(d1).isEqualTo(d2);
    }

    @Test
    @DisplayName("Tính khoảng cách haversineKmRaw trả về độ chính xác thô và đối xứng")
    void haversineKmRaw_test() {
        double raw1 = GeoUtils.haversineKmRaw(DHBK_LAT, DHBK_LNG, TAIXE1_LAT, TAIXE1_LNG);
        double raw2 = GeoUtils.haversineKmRaw(TAIXE1_LAT, TAIXE1_LNG, DHBK_LAT, DHBK_LNG);
        assertThat(raw1).isEqualTo(raw2);
        assertThat(raw1).isBetween(2.0, 2.01);

        double zeroRaw = GeoUtils.haversineKmRaw(DHBK_LAT, DHBK_LNG, DHBK_LAT, DHBK_LNG);
        assertThat(zeroRaw).isEqualTo(0.0);
    }

    @Test
    @DisplayName("Ném ngoại lệ IllegalArgumentException khi tọa độ vĩ độ ngoài phạm vi [-90, 90]")
    void haversineKm_invalidLatitude_throwsException() {
        assertThatThrownBy(() -> GeoUtils.haversineKm(91.0, 105.0, 21.0, 105.0))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining("[-90, 90]");

        assertThatThrownBy(() -> GeoUtils.haversineKm(21.0, 105.0, -90.5, 105.0))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining("[-90, 90]");
    }

    @Test
    @DisplayName("Ném ngoại lệ IllegalArgumentException khi tọa độ kinh độ ngoài phạm vi [-180, 180]")
    void haversineKm_invalidLongitude_throwsException() {
        assertThatThrownBy(() -> GeoUtils.haversineKm(21.0, -181.0, 21.0, 105.0))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining("[-180, 180]");

        assertThatThrownBy(() -> GeoUtils.haversineKm(21.0, 105.0, 21.0, 185.0))
                .isInstanceOf(IllegalArgumentException.class)
                .hasMessageContaining("[-180, 180]");
    }
}
