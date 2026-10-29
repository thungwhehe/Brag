package com.example.Brag.common;

/**
 * Tiện ích tính toán tọa độ địa lý và khoảng cách không gian (WGS84).
 * Phục vụ tính khoảng cách cuốc xe (FR-04), bán kính quét tìm xe (FR-27),
 * và chấm điểm ứng viên điều phối (FR-26).
 */
public final class GeoUtils {

    /** Bán kính Trái Đất chuẩn (km), khớp công thức trong db/seed/seed_dev.sql. */
    public static final double EARTH_RADIUS_KM = 6371.0;

    private GeoUtils() {
        // Utility class
    }

    /**
     * Tính khoảng cách đường chim bay giữa hai tọa độ theo công thức Haversine (km),
     * làm tròn 2 chữ số thập phân (khớp kiểu NUMERIC(6, 2) trong CSDL và hợp đồng Postman).
     *
     * @param lat1 Vĩ độ điểm 1 (-90.0 đến 90.0)
     * @param lng1 Kinh độ điểm 1 (-180.0 đến 180.0)
     * @param lat2 Vĩ độ điểm 2 (-90.0 đến 90.0)
     * @param lng2 Kinh độ điểm 2 (-180.0 đến 180.0)
     * @return Khoảng cách tính bằng km, làm tròn đến 2 chữ số thập phân
     */
    public static double haversineKm(double lat1, double lng1, double lat2, double lng2) {
        validateCoordinates(lat1, lng1, lat2, lng2);

        if (lat1 == lat2 && lng1 == lng2) {
            return 0.0;
        }

        double rawKm = calculateHaversineRaw(lat1, lng1, lat2, lng2);
        return Math.round(rawKm * 100.0) / 100.0;
    }

    /**
     * Tính khoảng cách Haversine thô (không làm tròn) cho các tác vụ cần độ chính xác cao.
     */
    public static double haversineKmRaw(double lat1, double lng1, double lat2, double lng2) {
        validateCoordinates(lat1, lng1, lat2, lng2);

        if (lat1 == lat2 && lng1 == lng2) {
            return 0.0;
        }

        return calculateHaversineRaw(lat1, lng1, lat2, lng2);
    }

    private static double calculateHaversineRaw(double lat1, double lng1, double lat2, double lng2) {
        double dLat = Math.toRadians(lat2 - lat1);
        double dLng = Math.toRadians(lng2 - lng1);

        double sinDLat2 = Math.sin(dLat / 2.0);
        double sinDLng2 = Math.sin(dLng / 2.0);

        double a = sinDLat2 * sinDLat2
                + Math.cos(Math.toRadians(lat1)) * Math.cos(Math.toRadians(lat2)) * sinDLng2 * sinDLng2;

        // Tránh lỗi miền giá trị do sai số dấu phẩy động
        double c = 2.0 * Math.asin(Math.sqrt(Math.min(1.0, Math.max(0.0, a))));
        return EARTH_RADIUS_KM * c;
    }

    private static void validateCoordinates(double lat1, double lng1, double lat2, double lng2) {
        validateLat(lat1, "Điểm 1 (lat1)");
        validateLng(lng1, "Điểm 1 (lng1)");
        validateLat(lat2, "Điểm 2 (lat2)");
        validateLng(lng2, "Điểm 2 (lng2)");
    }

    private static void validateLat(double lat, String name) {
        if (lat < -90.0 || lat > 90.0) {
            throw new IllegalArgumentException(name + " vĩ độ không hợp lệ, phải nằm trong khoảng [-90, 90]: " + lat);
        }
    }

    private static void validateLng(double lng, String name) {
        if (lng < -180.0 || lng > 180.0) {
            throw new IllegalArgumentException(name + " kinh độ không hợp lệ, phải nằm trong khoảng [-180, 180]: " + lng);
        }
    }
}
