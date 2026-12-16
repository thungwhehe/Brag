package com.example.Brag.traffic;

import com.example.Brag.common.error.ApiException;
import java.io.IOException;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.net.http.HttpTimeoutException;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import tools.jackson.databind.json.JsonMapper;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;

class TrafficServiceTest {
    private final JsonMapper json = JsonMapper.builder().build();
    private static final String AREA = "105.830,20.995,105.855,21.018";
    private static final String ROAD = """
            {"points":[{"lat":21.004,"lng":105.843},{"lat":21.005,"lng":105.844}]}
            """;

    @Test
    void convertsAllValidLinksWithMetricProperties() {
        var result = TrafficGeoJson.convert(json.readTree("""
                {"sourceUpdated":"2026-01-02T03:04:05Z","results":[
                  {"location":{"description":"Đại Cồ Việt","shape":{"links":[%s,%s]}},
                  "currentFlow":{"traversability":"open","speed":10,"freeFlow":15,"jamFactor":3.9,"confidence":0.7}}
                ]}
                """.formatted(ROAD, ROAD)));
        var geo = json.valueToTree(result);
        assertEquals("FeatureCollection", geo.get("type").asString());
        assertEquals("2026-01-02T03:04:05Z", geo.get("sourceUpdated").asString());
        assertEquals(2, geo.get("features").size());
        var feature = geo.at("/features/0");
        assertEquals("LineString", feature.at("/geometry/type").asString());
        assertEquals(105.843, feature.at("/geometry/coordinates/0/0").asDouble());
        assertEquals(21.004, feature.at("/geometry/coordinates/0/1").asDouble());
        var p = feature.get("properties");
        assertEquals("Đại Cồ Việt", p.get("description").asString());
        assertEquals(36, p.get("speedKmh").asDouble());
        assertEquals(54, p.get("freeFlowKmh").asDouble());
        assertEquals(.7, p.get("confidence").asDouble());
        assertEquals(3.9, p.get("jamFactor").asDouble());
        assertFalse(p.get("closed").asBoolean());
    }

    @Test
    void handlesClosuresUnknownFlowAndInvalidGeometryWithoutInventingTraffic() {
        var data = json.readTree("""
                {"sourceUpdated":"invalid","results":[null,{},
                  {"location":{"shape":{"links":[%s]}},"currentFlow":{"traversability":"closed"}},
                  {"location":{"shape":{"links":[%s]}},"currentFlow":{"traversability":"reversibleNotRoutable"}},
                  {"location":{"shape":{"links":[%s]}}},
                  {"location":{"shape":{"links":[{},%s,{"points":[{"lng":1,"lat":2}]},
                   {"points":[{"lng":1,"lat":2},{"lng":1,"lat":2}]},
                   {"points":[{"lng":1,"lat":2},{"lng":181,"lat":2},{"lng":3,"lat":4}]}]}},
                   "currentFlow":{"speed":0,"jamFactor":-1,"freeFlow":-2}}
                ]}
                """.formatted(ROAD, ROAD, ROAD, ROAD));
        var result = json.valueToTree(TrafficGeoJson.convert(data));
        assertFalse(result.has("sourceUpdated"));
        assertEquals(2, result.get("features").size());
        assertTrue(result.at("/features/0/properties/closed").asBoolean());
        var unknown = result.at("/features/1/properties");
        assertFalse(unknown.has("jamFactor"));
        assertFalse(unknown.has("freeFlowKmh"));
        assertEquals(0, unknown.get("speedKmh").asDouble());
        assertEquals(List.of(), TrafficGeoJson.convert(json.readTree("{\"results\":[]}")).get("features"));
        assertThrows(IllegalArgumentException.class, () -> TrafficGeoJson.convert(json.readTree("{}")));
    }

    @Test
    void boundsRejectMalformedReversedAndOversizedRegions() {
        assertEquals("105.83,20.995,105.855,21.018", TrafficService.validate(AREA));
        for (var bad : List.of("", "1,2", "2,1,1,2", "1,1,1,1", "1,2,1.1,2.1&other=3",
                "NaN,0,1,1", "0,0,0.3,0.3", "0,0,0.36,0.01", "179.99,0,180.1,0.01", "0,90,0.01,90.1")) {
            assertEquals(400, assertThrows(ApiException.class, () -> TrafficService.validate(bad)).getStatus().value());
        }
    }

    @Test
    void slidingWindowBoundsPerAccountAndGlobalRequests() {
        var clock = mock(Clock.class);
        var traffic = new TrafficService("", mock(HttpClient.class), clock);
        for (int i=0; i<12; i++) traffic.acquire(1);
        assertEquals(429, assertThrows(ApiException.class, () -> traffic.acquire(1)).getStatus().value());
        for (int i=0; i<78; i++) traffic.acquire(2+i);
        assertThrows(ApiException.class, () -> traffic.acquire(900));
        when(clock.millis()).thenReturn(60000L);
        assertDoesNotThrow(() -> traffic.acquire(1));
    }

    @Test
    @SuppressWarnings("unchecked")
    void requestsOnlyShapeAndBoundsAndNeverForwardsUpstreamErrors() throws Exception {
        var client = mock(HttpClient.class);
        var response = (HttpResponse<byte[]>) mock(HttpResponse.class);
        var traffic = new TrafficService("fixture-only", client, Clock.systemUTC());
        when(client.send(any(HttpRequest.class), any(HttpResponse.BodyHandler.class))).thenReturn(response);
        when(response.statusCode()).thenReturn(200);
        when(response.body()).thenReturn("{\"results\":[]}".getBytes(StandardCharsets.UTF_8));
        assertEquals(List.of(), traffic.flow(2L, AREA).get("features"));
        var capture = ArgumentCaptor.forClass(HttpRequest.class);
        verify(client).send(capture.capture(), any(HttpResponse.BodyHandler.class));
        var request = capture.getValue();
        assertEquals("data.traffic.hereapi.com", request.uri().getHost());
        assertEquals("/v7/flow", request.uri().getPath());
        assertEquals("in=bbox:105.83,20.995,105.855,21.018&locationReferencing=shape&apiKey=fixture-only",
                request.uri().getQuery());
        assertTrue(request.timeout().isPresent());
        for(int status : List.of(400,401,403,404,429,500,503)){
            when(response.statusCode()).thenReturn(status);
            var ex = assertThrows(ApiException.class, () -> traffic.flow(2L, AREA));
            assertEquals(TrafficService.failure(status).getCode(),ex.getCode());
            assertFalse(ex.getMessage().contains("fixture-only"));
        }
        when(client.send(any(HttpRequest.class), any(HttpResponse.BodyHandler.class)))
                .thenThrow(new HttpTimeoutException("fixture-only"), new IOException("fixture-only"));
        assertEquals(504,assertThrows(ApiException.class, () -> traffic.flow(2L, AREA)).getStatus().value());
        var ex = assertThrows(ApiException.class, () -> traffic.flow(2L, AREA));
        assertFalse(ex.getMessage().contains("fixture-only"));
        assertNull(ex.getCause());
        assertEquals("TRAFFIC_CONFIG",assertThrows(ApiException.class, () ->
                new TrafficService(" ",client,Clock.systemUTC()).flow(2L, AREA)).getCode());
    }
}
