package com.example.Brag.dispatch;

import com.example.Brag.auth.security.AuthUser;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** Reconnect endpoint from the frozen Postman contract (FR-10, TV2). */
@RestController
@RequestMapping("/api/v1/drivers/me/offers")
public class CurrentOfferController {

    private final DispatchService dispatchService;

    public CurrentOfferController(DispatchService dispatchService) {
        this.dispatchService = dispatchService;
    }

    @GetMapping("/current")
    @PreAuthorize("hasRole('DRIVER')")
    public ResponseEntity<CurrentOfferResponse> current(@AuthenticationPrincipal AuthUser currentUser) {
        return dispatchService.getCurrentOffer(currentUser.id())
                .map(ResponseEntity::ok)
                .orElseGet(() -> ResponseEntity.noContent().build());
    }
}
