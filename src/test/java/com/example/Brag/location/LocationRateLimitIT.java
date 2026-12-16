package com.example.Brag.location;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.support.IntegrationTestBase;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;

/** NFR-08: request thứ 31 trong một phút nhận 429 kèm Retry-After. */
class LocationRateLimitIT extends IntegrationTestBase {

    @Test
    void thirtyFirstLocationUpdateInOneMinute_returns429WithRetryAfter() throws Exception {
        TestUser taiXe = createDriver();

        for (int request = 1; request <= 30; request++) {
            mvc.perform(put(LocationRateLimitFilter.LOCATION_PATH)
                            .header(HttpHeaders.AUTHORIZATION, taiXe.bearer())
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"lat\":21.0055,\"lng\":105.8432}"))
                    .andExpect(status().isNoContent());
        }

        mvc.perform(put(LocationRateLimitFilter.LOCATION_PATH)
                        .header(HttpHeaders.AUTHORIZATION, taiXe.bearer())
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"lat\":21.0055,\"lng\":105.8432}"))
                .andExpect(status().isTooManyRequests())
                .andExpect(header().string(HttpHeaders.RETRY_AFTER, "2"))
                .andExpect(jsonPath("$.code").value("RATE_LIMITED"))
                .andExpect(jsonPath("$.status").value(429));
    }
}
