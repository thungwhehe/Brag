package com.example.Brag.carpool;

import com.example.Brag.auth.security.AuthUser;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1/carpool/bookings")
public class CarpoolBookingController {
    private final CarpoolDriverService service;

    public CarpoolBookingController(CarpoolDriverService service) {
        this.service = service;
    }

    @PostMapping("/{bookingId}/pickup")
    @PreAuthorize("hasRole('DRIVER')")
    public CarpoolBookingResponse pickUp(@PathVariable Long bookingId, @AuthenticationPrincipal AuthUser me) {
        return service.pickUp(bookingId, me.id());
    }
}
