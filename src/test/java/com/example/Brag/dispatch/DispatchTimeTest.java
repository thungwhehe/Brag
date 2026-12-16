package com.example.Brag.dispatch;

import com.example.Brag.ride.GoongRoads.Travel;
import org.junit.jupiter.api.Test;

import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;

class DispatchTimeTest {
    private final List<DriverCandidate> drivers = List.of(
            new DriverCandidate(1L, .5, 0),
            new DriverCandidate(2L, 1.1, .5));

    @Test
    void roadMinutesTakePriorityOverStraightLineDistance() {
        var result = CascadeDispatchService.best(drivers, Map.of(
                1L, new Travel(4.2, 10), 2L, new Travel(1.6, 4)));
        assertEquals(2L, result.getDriverId());
        assertEquals(1.6, result.getDistanceKm());
        assertEquals(5, result.getScore());
    }

    @Test
    void penaltyAndFallbackHaveConsistentUnits() {
        assertEquals(1L, CascadeDispatchService.best(drivers, Map.of(
                1L, new Travel(2.1, 4.5), 2L, new Travel(1.6, 4))).getDriverId());
        assertEquals(2L, CascadeDispatchService.best(drivers, Map.of(2L, new Travel(1.6, 4))).getDriverId());
        assertEquals(1L, CascadeDispatchService.best(drivers, Map.of()).getDriverId());
    }
}
