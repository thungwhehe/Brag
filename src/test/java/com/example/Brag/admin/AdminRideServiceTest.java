package com.example.Brag.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.example.Brag.admin.dto.AdminRideDetailResponse;
import com.example.Brag.admin.dto.AdminRideResponse;
import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.error.ErrorCodes;
import com.example.Brag.common.web.PageResponse;
import com.example.Brag.dispatch.RideStatus;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.HttpStatus;

@ExtendWith(MockitoExtension.class)
class AdminRideServiceTest {

    @Mock
    private AdminRideQueryRepository rides;

    private AdminRideService service;

    @BeforeEach
    void setUp() {
        service = new AdminRideService(rides);
    }

    @Test
    void dateFilter_usesVietnamDayBoundariesAndIncludesWholeEndDay() {
        // 01/11 00:00 giờ VN = 31/10 17:00 UTC; hết ngày 30/11 giờ VN = 30/11 17:00 UTC
        Instant from = Instant.parse("2026-10-31T17:00:00Z");
        Instant before = Instant.parse("2026-11-30T17:00:00Z");
        when(rides.count(RideStatus.COMPLETED, from, before)).thenReturn(1L);
        when(rides.find(RideStatus.COMPLETED, from, before, 20, 0)).thenReturn(List.of(ride(7L)));

        PageResponse<AdminRideResponse> page = service.listRides(RideStatus.COMPLETED,
                LocalDate.parse("2026-11-01"), LocalDate.parse("2026-11-30"), 0, 20);

        assertThat(page.content()).extracting(AdminRideResponse::id).containsExactly(7L);
        assertThat(page.totalElements()).isEqualTo(1);
        assertThat(page.totalPages()).isEqualTo(1);
    }

    @Test
    void sameFromAndTo_coversOneVietnamDay() {
        Instant from = Instant.parse("2026-11-04T17:00:00Z");
        Instant before = Instant.parse("2026-11-05T17:00:00Z");
        when(rides.count(null, from, before)).thenReturn(0L);

        service.listRides(null, LocalDate.parse("2026-11-05"), LocalDate.parse("2026-11-05"), 0, 20);

        verify(rides).count(null, from, before);
    }

    @Test
    void fromAfterTo_returns400() {
        assertThatThrownBy(() -> service.listRides(null, LocalDate.parse("2026-11-30"),
                LocalDate.parse("2026-11-01"), 0, 20))
                .isInstanceOfSatisfying(ApiException.class, ex -> {
                    assertThat(ex.getStatus()).isEqualTo(HttpStatus.BAD_REQUEST);
                    assertThat(ex.getCode()).isEqualTo(ErrorCodes.VALIDATION_ERROR);
                });
    }

    @Test
    void pagingIsClampedAndOffsetComputed() {
        when(rides.count(null, null, null)).thenReturn(250L);
        when(rides.find(null, null, null, 100, 200)).thenReturn(List.of());

        PageResponse<AdminRideResponse> page = service.listRides(null, null, null, 2, 1000);

        assertThat(page.page()).isEqualTo(2);
        assertThat(page.size()).isEqualTo(100);
        assertThat(page.totalPages()).isEqualTo(3);
    }

    @Test
    void emptyResult_skipsPageQuery() {
        when(rides.count(null, null, null)).thenReturn(0L);

        PageResponse<AdminRideResponse> page = service.listRides(null, null, null, -1, 0);

        assertThat(page.content()).isEmpty();
        assertThat(page.page()).isZero();
        assertThat(page.size()).isEqualTo(1);
        assertThat(page.totalPages()).isZero();
        verify(rides, never()).find(any(), any(), any(), anyInt(), anyLong());
    }

    @Test
    void detail_includesDispatchAttempts() {
        AdminRideDetailResponse.DispatchAttempt attempt = new AdminRideDetailResponse.DispatchAttempt(
                9000L, 6L, "Hoàng Tài Hai", 3, 0.05, 0.05, Instant.EPOCH, Instant.EPOCH.plusSeconds(15),
                null, "TIMEOUT");
        when(rides.findById(7L)).thenReturn(Optional.of(ride(7L)));
        when(rides.findDispatchAttempts(7L)).thenReturn(List.of(attempt));

        AdminRideDetailResponse detail = service.getRide(7L);

        assertThat(detail.ride().id()).isEqualTo(7L);
        assertThat(detail.dispatchAttempts()).containsExactly(attempt);
    }

    @Test
    void detail_unknownRide_returns404() {
        when(rides.findById(999L)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.getRide(999L))
                .isInstanceOfSatisfying(ApiException.class,
                        ex -> assertThat(ex.getStatus()).isEqualTo(HttpStatus.NOT_FOUND));
    }

    private static AdminRideResponse ride(long id) {
        return new AdminRideResponse(id, RideStatus.COMPLETED,
                new AdminRideResponse.Passenger(2L, "Khách", "0900000002"), null,
                new AdminRideResponse.Location(21.005, 105.843, "Đón"),
                new AdminRideResponse.Location(21.0288, 105.8522, "Đến"),
                2.81, 1.0, 38000, "VND", 3, Instant.EPOCH, null, null, null, null, null, null);
    }
}
