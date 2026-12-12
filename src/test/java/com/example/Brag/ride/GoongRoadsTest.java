package com.example.Brag.ride;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.ride.dto.GeoPointRequest;
import com.example.Brag.user.VehicleType;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.json.JsonMapper;

import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.*;

class GoongRoadsTest {
    private final JsonMapper json = JsonMapper.builder().build();
    private static final String ABC = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad";

    @Test
    void selectsByGeometryAndSumsLegsBeforeRounding() {
        var routes = json.readTree("""
                {"routes":[
                  {"overview_polyline":{"points":"x"},"legs":[{"distance":{"value":1000}}]},
                  {"overview_polyline":{"points":"abc"},"legs":[{"distance":{"value":1014}},{"distance":{"value":2214}}]}
                ]}
                """);
        assertEquals(1.0, GoongRoads.choose(routes, null).km());
        assertEquals(new GoongRoads.Road(ABC, 3.23), GoongRoads.choose(routes, ABC));
        var e = assertThrows(ApiException.class, () -> GoongRoads.choose(routes, "0".repeat(64)));
        assertEquals("ROUTE_CHANGED", e.getCode());
    }

    @Test
    void missingLegDistanceIsNotAFreeRide() {
        var data = json.readTree("""
                {"routes":[{"overview_polyline":{"points":"abc"},"legs":[{"distance":{"value":1200}},{}]}]}
                """);
        var e = assertThrows(ApiException.class, () -> GoongRoads.choose(data, ABC));
        assertEquals("ROAD_UNAVAILABLE", e.getCode());
    }

    @Test
    void unconfiguredServerNeverAcceptsAClientSelectedRoad() {
        var service = new GoongRoads("");
        var a = new GeoPointRequest(21.0, 105.8, null);
        var b = new GeoPointRequest(21.02, 105.8, null);
        var quote = service.quote(a, b, VehicleType.CAR_4, null);
        assertNull(quote.id());
        assertEquals(2.22, quote.km(), .01);
        assertThrows(ApiException.class, () -> service.quote(a, b, VehicleType.CAR_4, ABC));
    }

    @Test
    void matrixRetainsOriginIdentityAndIgnoresInvalidRows() {
        var drivers = List.of(new GoongRoads.Origin(7, 21, 105), new GoongRoads.Origin(9, 21, 106));
        var rows = json.readTree("""
                [{"elements":[{"status":"NOT_FOUND"}]},
                 {"elements":[{"status":"OK","duration":{"value":150},"distance":{"value":1250}}]}]
                """);
        assertEquals(Map.of(9L, new GoongRoads.Travel(1.25, 2.5)), GoongRoads.parseTimes(drivers, rows));
        assertTrue(GoongRoads.parseTimes(drivers.subList(0, 1), rows).isEmpty());
    }
}
