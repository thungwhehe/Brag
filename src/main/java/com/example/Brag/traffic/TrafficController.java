package com.example.Brag.traffic;

import com.example.Brag.auth.security.AuthUser;
import java.util.Map;
import org.springframework.http.CacheControl;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class TrafficController {
    private final TrafficService traffic;

    public TrafficController(TrafficService traffic) {
        this.traffic = traffic;
    }

    @GetMapping("/api/v1/traffic/flow")
    public ResponseEntity<Map<String, Object>> flow(@AuthenticationPrincipal AuthUser user,
                                                    @RequestParam String bbox) {
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                .body(traffic.flow(user.id(), bbox));
    }
}
