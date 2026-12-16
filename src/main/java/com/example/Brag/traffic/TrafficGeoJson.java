package com.example.Brag.traffic;

import java.time.Instant;
import java.time.format.DateTimeParseException;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import tools.jackson.databind.JsonNode;

/** Only forward known fields. HERE speeds are m/s, GeoJSON coordinates are longitude first. */
final class TrafficGeoJson {
    private TrafficGeoJson() {}

    static Map<String, Object> convert(JsonNode data) {
        var results = data.path("results");
        if (!results.isArray()) throw new IllegalArgumentException("Missing flow results");
        var features = new ArrayList<Map<String, Object>>();
        var collection = new LinkedHashMap<String, Object>();
        collection.put("type", "FeatureCollection");
        collection.put("features", features);
        var updated = data.path("sourceUpdated");
        if (updated.isString()) {
            try {
                collection.put("sourceUpdated", Instant.parse(updated.asString()).toString());
            } catch (DateTimeParseException ignored) {
                // The client can still show the time of the successful request.
            }
        }
        for (var result : results) {
            var location = result.path("location");
            var links = location.path("shape").path("links");
            if (!links.isArray()) continue;
            var flow = result.path("currentFlow");
            String traversal = flow.path("traversability").asString("");
            if ("reversibleNotRoutable".equals(traversal)) continue;
            var props = new LinkedHashMap<String, Object>();
            var name = location.path("description");
            if (name.isString()) props.put("description", name.asString());
            if (!traversal.isBlank()) props.put("traversability", traversal);
            props.put("closed", "closed".equals(traversal));
            metric(props, "speedKmh", flow.path("speed"), 3.6, Double.MAX_VALUE);
            metric(props, "freeFlowKmh", flow.path("freeFlow"), 3.6, Double.MAX_VALUE);
            metric(props, "confidence", flow.path("confidence"), 1, 1);
            metric(props, "jamFactor", flow.path("jamFactor"), 1, 10);
            if (!props.containsKey("speedKmh") && !props.containsKey("jamFactor")
                    && !props.containsKey("freeFlowKmh") && !"closed".equals(traversal)) continue;
            for (var link : links) {
                var points = coordinates(link.path("points"));
                if (points.isEmpty()) continue;
                features.add(Map.of("type", "Feature",
                        "geometry", Map.of("type", "LineString", "coordinates", points),
                        "properties", props));
            }
        }
        return collection;
    }

    private static void metric(Map<String, Object> props, String key, JsonNode node, double scale, double max) {
        if (!node.isNumber()) return;
        double value = node.asDouble();
        if (value >= 0 && value <= max && Double.isFinite(value * scale)) props.put(key, value * scale);
    }

    private static List<List<Double>> coordinates(JsonNode points) {
        if (!points.isArray() || points.size() < 2) return List.of();
        var line = new ArrayList<List<Double>>();
        for (var point : points) {
            var lat = point.path("lat");
            var lng = point.path("lng");
            // Never bridge a gap across an invalid vertex.
            if (!lat.isNumber() || !lng.isNumber()
                    || !(Math.abs(lat.asDouble()) <= 90 && Math.abs(lng.asDouble()) <= 180)) return List.of();
            var pair = List.of(lng.asDouble(), lat.asDouble());
            if (line.isEmpty() || !pair.equals(line.getLast())) line.add(pair);
        }
        return line.size() >= 2 ? line : List.of();
    }
}
