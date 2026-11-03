package com.example.Brag.carpool;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.error.ErrorCodes;
import java.math.BigDecimal;
import java.time.Instant;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.HttpStatus;

@ExtendWith(MockitoExtension.class)
class CarpoolTripServiceTest {

    private static final Instant DEPARTURE = Instant.parse("2026-11-20T23:00:00Z");

    @Mock
    private CarpoolTripRepository trips;

    private CarpoolTripService service;

    @BeforeEach
    void setUp() {
        service = new CarpoolTripService(trips);
    }

    @Test
    void createTrip_createsOpenTripWithAllSeatsAvailable() {
        when(trips.findDriverSummaryById(5L)).thenReturn(Optional.of(driver(true)));
        when(trips.save(any(CarpoolTrip.class))).thenAnswer(inv -> inv.getArgument(0));

        CarpoolTripResponse response = service.createTrip(5L, request("  Đại học Bách khoa Hà Nội  "));

        assertThat(response.status()).isEqualTo(CarpoolTripStatus.OPEN);
        assertThat(response.totalSeats()).isEqualTo((short) 3);
        assertThat(response.availableSeats()).isEqualTo((short) 3);
        assertThat(response.pricePerSeat()).isEqualTo(120_000L);
        assertThat(response.currency()).isEqualTo("VND");
        assertThat(response.departureTime()).isEqualTo(DEPARTURE);
        assertThat(response.origin().text()).isEqualTo("Đại học Bách khoa Hà Nội");   // đã trim
        assertThat(response.origin().lat()).isEqualTo(21.005);
        assertThat(response.destination().text()).isEqualTo("Sân bay Nội Bài");
        assertThat(response.driver().id()).isEqualTo(5L);
        assertThat(response.driver().vehiclePlate()).isEqualTo("29A-111.11");
    }

    @Test
    void createTrip_driverProfileMissing_returns404AndSavesNothing() {
        when(trips.findDriverSummaryById(99L)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.createTrip(99L, request("Bách khoa")))
                .isInstanceOfSatisfying(ApiException.class, ex -> {
                    assertThat(ex.getStatus()).isEqualTo(HttpStatus.NOT_FOUND);
                    assertThat(ex.getCode()).isEqualTo(ErrorCodes.NOT_FOUND);
                });
        verify(trips, never()).save(any());
    }

    @Test
    void createTrip_driverNotApproved_returns409AndSavesNothing() {
        when(trips.findDriverSummaryById(11L)).thenReturn(Optional.of(driver(false)));

        assertThatThrownBy(() -> service.createTrip(11L, request("Bách khoa")))
                .isInstanceOfSatisfying(ApiException.class, ex -> {
                    assertThat(ex.getStatus()).isEqualTo(HttpStatus.CONFLICT);
                    assertThat(ex.getCode()).isEqualTo(ErrorCodes.DRIVER_NOT_APPROVED);
                });
        verify(trips, never()).save(any());
    }

    private static CreateCarpoolTripRequest request(String originText) {
        return new CreateCarpoolTripRequest(
                new CarpoolLocationRequest(originText, new BigDecimal("21.005"), new BigDecimal("105.843")),
                new CarpoolLocationRequest("Sân bay Nội Bài", new BigDecimal("21.2212"), new BigDecimal("105.8072")),
                DEPARTURE, 3, 120_000L);
    }

    private static CarpoolTripRepository.DriverSummaryProjection driver(boolean approved) {
        return new CarpoolTripRepository.DriverSummaryProjection() {
            public Long getId() {
                return 5L;
            }

            public String getFullName() {
                return "Phạm Tài Một";
            }

            public String getPhone() {
                return "0910000001";
            }

            public String getVehiclePlate() {
                return "29A-111.11";
            }

            public String getVehicleType() {
                return "CAR_4";
            }

            public Boolean getApproved() {
                return approved;
            }
        };
    }
}
