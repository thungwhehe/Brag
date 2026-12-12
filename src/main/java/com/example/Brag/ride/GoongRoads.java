package com.example.Brag.ride;

import com.example.Brag.common.GeoUtils;
import com.example.Brag.common.error.ApiException;
import com.example.Brag.ride.dto.GeoPointRequest;
import com.example.Brag.user.VehicleType;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

import java.io.IOException;
import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Duration;
import java.util.HashMap;
import java.util.HexFormat;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;

/** Only provider responses are authoritative for pricing. Never log URLs containing keys. */
@Component
public class GoongRoads {
    public record Road(String id, double km) {}
    public record Origin(long id, double lat, double lng) {}
    public record Travel(double km, double minutes) {}
    private final String key;
    private final HttpClient client = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(2)).build();
    private final JsonMapper mapper = JsonMapper.builder().build();

    public GoongRoads(@Value("${brag.goong.key:}") String key) {
        this.key = key.trim();
    }

    public boolean enabled() { return !key.isEmpty(); }

    private JsonNode get(String path, String query) {
        try {
            var request = HttpRequest.newBuilder(URI.create("https://rsapi.goong.io/" + path + "?" + query
                    + "&api_key=" + URLEncoder.encode(key, StandardCharsets.UTF_8)))
                    .timeout(Duration.ofSeconds(4)).header("User-Agent", "BragApp/1.0").GET().build();
            var result = client.send(request, HttpResponse.BodyHandlers.ofString());
            if (result.statusCode() == 200) return mapper.readTree(result.body());
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        } catch (IOException | RuntimeException ignored) {
            // Deliberately omit the URI and the provider's response.
        }
        throw unavailable();
    }

    private static ApiException unavailable() {
        return new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "ROAD_UNAVAILABLE",
                "Không lấy được lộ trình để tính cước. Vui lòng thử lại.");
    }

    private static String vehicle(VehicleType type) {
        return type == VehicleType.MOTORBIKE ? "bike" : "car";
    }

    public Road quote(GeoPointRequest from, GeoPointRequest to, VehicleType type, String requested) {
        if (!enabled()) {
            if (requested != null) throw ApiException.conflict("ROUTE_CHANGED", "Vui lòng tải lại báo giá.");
            return new Road(null, GeoUtils.haversineKm(from.lat(), from.lng(), to.lat(), to.lng()));
        }
        String query = "origin=" + from.lat() + "," + from.lng() + "&destination=" + to.lat() + "," + to.lng()
                + "&vehicle=" + vehicle(type) + "&alternatives=true";
        return choose(get("Direction", query), requested);
    }

    static Road choose(JsonNode data, String requested) {
        var routes = data.path("routes");
        if (!routes.isArray() || routes.isEmpty()) throw unavailable();
        for (var route : routes) {
            String line = route.path("overview_polyline").path("points").asString("");
            if (line.isBlank()) continue;
            String id;
            try {
                id = HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256")
                        .digest(line.getBytes(StandardCharsets.UTF_8)));
            } catch (NoSuchAlgorithmException e) { throw new IllegalStateException(e); }
            if (requested != null && !requested.equals(id)) continue;
            var legs = route.path("legs");
            if (!legs.isArray() || legs.isEmpty()) throw unavailable();
            double meters = 0;
            for (var leg : legs) {
                var d = leg.path("distance").path("value");
                if (!d.isNumber() || !(d.asDouble() >= 0)) throw unavailable();
                meters += d.asDouble();
            }
            if (!(meters > 0 && meters < 9_999_990)) throw unavailable();
            return new Road(id, Math.max(.01, Math.round(meters / 10) / 100.0));
        }
        throw ApiException.conflict("ROUTE_CHANGED", "Lộ trình đã thay đổi. Vui lòng chọn lại tuyến.");
    }

    public Map<Long, Travel> times(List<Origin> origins, double lat, double lng, VehicleType type) {
        if (!enabled() || origins.isEmpty()) return Map.of();
        String points = origins.stream().map(p -> p.lat + "," + p.lng).collect(Collectors.joining("%7C"));
        try {
            var rows = get("DistanceMatrix", "origins=" + points + "&destinations=" + lat + "," + lng
                    + "&vehicle=" + vehicle(type)).path("rows");
            return parseTimes(origins, rows);
        } catch (ApiException e) {
            return Map.of(); // Dispatch can safely use the original geo ranking.
        }
    }

    static Map<Long, Travel> parseTimes(List<Origin> origins, JsonNode rows) {
        if (!rows.isArray() || rows.size() != origins.size()) return Map.of();
        Map<Long, Travel> times = new HashMap<>();
        for (int i = 0; i < origins.size(); i++) {
            var item = rows.path(i).path("elements").path(0);
            double m = item.path("distance").path("value").asDouble(-1);
            double sec = item.path("duration").path("value").asDouble(-1);
            if ("OK".equals(item.path("status").asString("")) && m >= 0 && m < 9999990 && sec >= 0 && sec < 500000) {
                times.put(origins.get(i).id, new Travel(m / 1000, sec / 60));
            }
        }
        return times;
    }
}
