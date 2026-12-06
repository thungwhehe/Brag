package com.example.Brag.carpool;

import com.example.Brag.auth.security.AuthUser;
import jakarta.validation.Valid;
import java.net.URI;
import java.util.List;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** Xe ghép (Postman thư mục 07). Mã tài xế lấy từ JWT, client không gửi driverId. */
@RestController
@RequestMapping("/api/v1/carpool/trips")
public class CarpoolTripController {

    private final CarpoolTripService service;
    private final CarpoolBookingService bookings;
    private final CarpoolDriverService driverService;

    public CarpoolTripController(CarpoolTripService service, CarpoolBookingService bookings,
                                 CarpoolDriverService driverService) {
        this.service = service;
        this.bookings = bookings;
        this.driverService = driverService;
    }

    @PostMapping
    @PreAuthorize("hasRole('DRIVER')")
    public ResponseEntity<CarpoolTripResponse> createTrip(@AuthenticationPrincipal AuthUser me,
                                                          @Valid @RequestBody CreateCarpoolTripRequest request) {
        CarpoolTripResponse response = service.createTrip(me.id(), request);
        return ResponseEntity.created(URI.create("/api/v1/carpool/trips/" + response.id())).body(response);
    }

    @GetMapping
    public com.example.Brag.common.web.PageResponse<CarpoolTripResponse> list(
            @RequestParam(required = false, name = "from") String origin,
            @RequestParam(required = false, name = "to") String destination,
            @RequestParam(defaultValue = "0") int page, @RequestParam(defaultValue = "20") int size) {
        return bookings.listTrips(origin, destination, page, size);
    }

    @GetMapping("/{tripId}")
    public CarpoolTripResponse detail(@PathVariable Long tripId) {
        return bookings.getTrip(tripId);
    }

    @GetMapping("/mine")
    @PreAuthorize("hasRole('DRIVER')")
    public com.example.Brag.common.web.PageResponse<CarpoolTripResponse> mine(
            @AuthenticationPrincipal AuthUser me, @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "20") int size) {
        return bookings.myTrips(me.id(), page, size);
    }

    @PostMapping("/{tripId}/bookings")
    @PreAuthorize("hasRole('PASSENGER')")
    public ResponseEntity<CarpoolBookingResponse> book(@PathVariable Long tripId,
            @AuthenticationPrincipal AuthUser me, @Valid @RequestBody CreateCarpoolBookingRequest request) {
        CarpoolBookingResponse response = bookings.book(tripId, me.id(), request);
        return ResponseEntity.created(URI.create("/api/v1/carpool/bookings/" + response.id())).body(response);
    }

    @GetMapping("/{tripId}/bookings")
    @PreAuthorize("hasRole('DRIVER')")
    public List<CarpoolBookingResponse> listBookings(@PathVariable Long tripId,
            @AuthenticationPrincipal AuthUser me) {
        return driverService.listBookings(tripId, me.id());
    }

    @PostMapping("/{tripId}/start")
    @PreAuthorize("hasRole('DRIVER')")
    public CarpoolTripResponse start(@PathVariable Long tripId, @AuthenticationPrincipal AuthUser me) {
        return driverService.start(tripId, me.id());
    }

    @PostMapping("/{tripId}/complete")
    @PreAuthorize("hasRole('DRIVER')")
    public CarpoolTripResponse complete(@PathVariable Long tripId, @AuthenticationPrincipal AuthUser me) {
        return driverService.complete(tripId, me.id());
    }
}
