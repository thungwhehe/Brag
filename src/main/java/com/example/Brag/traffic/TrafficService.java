package com.example.Brag.traffic;

import com.example.Brag.common.error.ApiException;
import java.io.IOException;
import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.net.http.HttpTimeoutException;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.time.Duration;
import java.util.ArrayDeque;
import java.util.Map;
import java.util.stream.Collectors;
import java.util.stream.DoubleStream;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import tools.jackson.databind.json.JsonMapper;

@Service
public class TrafficService {
    private static final String FLOW = "https://data.traffic.hereapi.com/v7/flow";
    private final String key;
    private final HttpClient http;
    private final Clock clock;
    private final JsonMapper json = JsonMapper.builder().build();
    private record Attempt(long user, long at) {}
    private final ArrayDeque<Attempt> attempts = new ArrayDeque<>();

    @Autowired
    public TrafficService(@Value("${brag.traffic.key:}") String key) {
        this(key, HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(3)).build(), Clock.systemUTC());
    }

    TrafficService(String key, HttpClient http, Clock clock) {
        this.key = key.trim();
        this.http = http;
        this.clock = clock;
    }

    static String validate(String bbox) {
        if (bbox != null && bbox.length() <= 100 && bbox.matches("-?[0-9]+(\\.[0-9]+)?(,-?[0-9]+(\\.[0-9]+)?){3}")) {
            var v = java.util.Arrays.stream(bbox.split(",")).mapToDouble(Double::parseDouble).toArray();
            double width = v[2] - v[0], height = v[3] - v[1];
            if (v[0] >= -180 && v[2] <= 180 && v[1] >= -90 && v[3] <= 90
                    && width > 0 && height > 0 && width <= .35 && height <= .35 && width * height <= .05) {
                return DoubleStream.of(v).mapToObj(d -> java.math.BigDecimal.valueOf(d).toPlainString())
                        .collect(Collectors.joining(","));
            }
        }
        throw ApiException.badRequest("TRAFFIC_BOUNDS", "Vùng xem không hợp lệ hoặc quá rộng. Hãy phóng to bản đồ.");
    }

    // A bounded sliding window of request metadata only. No traffic data is cached.
    synchronized void acquire(long user) {
        long now = clock.millis();
        while (!attempts.isEmpty() && attempts.peek().at() <= now - 60_000) attempts.remove();
        if (attempts.size() >= 90 || attempts.stream().filter(a -> a.user() == user).count() >= 12) {
            throw failure(429);
        }
        attempts.add(new Attempt(user, now));
    }

    public Map<String, Object> flow(long user, String bbox) {
        String bounds = validate(bbox);
        if (key.isBlank()) {
            throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "TRAFFIC_CONFIG",
                    "Máy chủ chưa cấu hình dịch vụ giao thông.");
        }
        acquire(user);
        try {
            var request = HttpRequest.newBuilder(URI.create(FLOW + "?in=bbox:" + bounds
                    + "&locationReferencing=shape&apiKey=" + URLEncoder.encode(key, StandardCharsets.UTF_8)))
                    .timeout(Duration.ofSeconds(7)).header("Accept", "application/json").GET().build();
            var response = http.send(request, HttpResponse.BodyHandlers.ofByteArray());
            if (response.statusCode() == 204) return TrafficGeoJson.convert(json.readTree("{\"results\":[]}"));
            if (response.statusCode() != 200) throw failure(response.statusCode());
            return TrafficGeoJson.convert(json.readTree(response.body()));
        } catch (ApiException e) {
            throw e;
        } catch (HttpTimeoutException e) {
            throw failure(504);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw failure(503);
        } catch (IOException | RuntimeException e) {
            // Do not propagate exception messages, upstream bodies or credential-bearing URIs.
            throw failure(502);
        }
    }

    static ApiException failure(int status) {
        return switch (status) {
            case 400 -> ApiException.badRequest("TRAFFIC_BOUNDS", "Dịch vụ từ chối vùng xem. Hãy phóng to bản đồ.");
            // Upstream credentials are distinct from the user's application session.
            case 401 -> new ApiException(HttpStatus.BAD_GATEWAY, "TRAFFIC_CREDENTIALS",
                    "Khóa dịch vụ giao thông không hợp lệ.");
            case 403 -> new ApiException(HttpStatus.BAD_GATEWAY, "TRAFFIC_PERMISSION",
                    "Máy chủ chưa có quyền truy cập giao thông.");
            case 404, 422 -> new ApiException(HttpStatus.UNPROCESSABLE_CONTENT, "TRAFFIC_REGION",
                    "Chưa có dữ liệu giao thông cho khu vực này.");
            case 429 -> new ApiException(HttpStatus.TOO_MANY_REQUESTS, "TRAFFIC_LIMIT",
                    "Đã đạt giới hạn truy vấn giao thông. Vui lòng thử lại sau.");
            case 504 -> new ApiException(HttpStatus.GATEWAY_TIMEOUT, "TRAFFIC_TIMEOUT",
                    "Dịch vụ giao thông phản hồi quá chậm.");
            default -> new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "TRAFFIC_UNAVAILABLE",
                    "Tạm thời không tải được dữ liệu giao thông.");
        };
    }
}
