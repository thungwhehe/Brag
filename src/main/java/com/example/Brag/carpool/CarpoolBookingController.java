package com.example.Brag.carpool;

import com.example.Brag.auth.security.AuthUser;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1/carpool/bookings")
public class CarpoolBookingController {
    private final CarpoolDriverService service;
    private final CarpoolBookingService bookings;

    public CarpoolBookingController(CarpoolDriverService service, CarpoolBookingService bookings) {
        this.service = service;
        this.bookings = bookings;
    }

    @GetMapping("/mine")
    @PreAuthorize("hasRole('PASSENGER')")
    public com.example.Brag.common.web.PageResponse<CarpoolMyBookingResponse> mine(
            @AuthenticationPrincipal AuthUser me, @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "20") int size) {
        return bookings.myBookings(me.id(), page, size);
    }

    @PostMapping("/{bookingId}/pickup")
    @PreAuthorize("hasRole('DRIVER')")
    public CarpoolBookingResponse pickUp(@PathVariable Long bookingId, @AuthenticationPrincipal AuthUser me) {
        return service.pickUp(bookingId, me.id());
    }
}
