package com.example.Brag.carpool;

import jakarta.validation.Valid;
import java.net.URI;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1/carpool/trips")
public class CarpoolTripController {

    private final CarpoolActorResolver actorResolver;
    private final CarpoolTripService service;

    public CarpoolTripController(CarpoolActorResolver actorResolver, CarpoolTripService service) {
        this.actorResolver = actorResolver;
        this.service = service;
    }

    @PostMapping
    public ResponseEntity<CarpoolTripResponse> createTrip(@Valid @RequestBody CreateCarpoolTripRequest request) {
        CarpoolTripResponse response = service.createTrip(actorResolver.requireDriverId(), request);
        return ResponseEntity.created(URI.create("/api/v1/carpool/trips/" + response.id())).body(response);
    }
}
