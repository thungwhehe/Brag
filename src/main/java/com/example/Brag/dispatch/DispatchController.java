package com.example.Brag.dispatch;

import com.example.Brag.auth.security.AuthUser;
import com.example.Brag.ride.dto.RideResponse;
import org.springframework.http.HttpStatus;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/** REST actions from the frozen ride offer contract, implemented by TV2 Dispatch. */
@RestController
@RequestMapping("/api/v1/rides")
public class DispatchController {

    private final DispatchService dispatchService;

    public DispatchController(DispatchService dispatchService) {
        this.dispatchService = dispatchService;
    }

    @PostMapping("/{rideId}/accept")
    @PreAuthorize("hasRole('DRIVER')")
    public RideResponse accept(@AuthenticationPrincipal AuthUser currentUser,
                               @PathVariable Long rideId) {
        return dispatchService.acceptRide(currentUser.id(), rideId);
    }

    @PostMapping("/{rideId}/reject")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    @PreAuthorize("hasRole('DRIVER')")
    public void reject(@AuthenticationPrincipal AuthUser currentUser,
                       @PathVariable Long rideId) {
        dispatchService.rejectRide(currentUser.id(), rideId);
    }
}
