package com.example.Brag.carpool;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.support.IntegrationTestBase;
import java.math.BigDecimal;
import java.time.Instant;
import java.util.List;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.RepeatedTest;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

/** UC-20/21: JWT thật, khóa giao dịch và lưu trạng thái trên PostgreSQL 16. */
class CarpoolDriverIT extends IntegrationTestBase {
    @Autowired CarpoolTripRepository trips;
    @Autowired CarpoolBookingRepository bookings;
    @Autowired CarpoolDriverService service;
    @Autowired CarpoolBookingService bookingService;
    private TestUser driver;
    private TestUser passenger;
    private CarpoolTrip trip;
    private CarpoolBooking booking;

    @BeforeEach
    void setUp() {
        driver = createDriver();
        passenger = createPassenger();
        trip = trips.saveAndFlush(new CarpoolTrip(driver.id(), "Bách khoa", 21, 105,
                "Nội Bài", 22, 106, Instant.now().plusSeconds(3600), (short) 3, 120_000));
        booking = bookings.findById(bookingService.book(trip.getId(), passenger.id(),
                bookingRequest(1)).id()).orElseThrow();
    }

    @Test
    void driverListsPickupsAndCompletesTripLeavingNoShowConfirmed() throws Exception {
        TestUser noShow = createPassenger();
        long noShowBookingId = bookingService.book(trip.getId(), noShow.id(),
                bookingRequest(1)).id();
        CarpoolBooking cancelled = new CarpoolBooking(trip, createPassenger().id(), (short) 1, "Đã hủy", 21, 105);
        ReflectionTestUtils.setField(cancelled, "status", CarpoolBookingStatus.CANCELLED);
        bookings.saveAndFlush(cancelled);

        mvc.perform(withAuth(get("/api/v1/carpool/trips/{id}/bookings", trip.getId()), driver))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(2))
                .andExpect(jsonPath("$[0].id").value(booking.getId()))
                .andExpect(jsonPath("$[0].passenger.id").value(passenger.id()))
                .andExpect(jsonPath("$[0].passenger.phone").value("0900000000"))
                .andExpect(jsonPath("$[0].pickup.text").value("Cổng trường"))
                .andExpect(jsonPath("$[0].totalPrice").value(120000))
                .andExpect(jsonPath("$[1].id").value(noShowBookingId));
        mvc.perform(withAuth(request("start"), driver))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("IN_PROGRESS"));
        Instant startedAt = trips.findById(trip.getId()).orElseThrow().getStartedAt();
        assertThat(startedAt).isNotNull();
        mvc.perform(withAuth(request("pickup"), driver))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("PICKED_UP"))
                .andExpect(jsonPath("$.pickedUpAt").isNotEmpty());
        Instant pickedUpAt = bookings.findById(booking.getId()).orElseThrow().getPickedUpAt();
        mvc.perform(withAuth(request("pickup"), driver))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("INVALID_STATE_TRANSITION"));
        assertThat(bookings.findById(booking.getId()).orElseThrow().getPickedUpAt()).isEqualTo(pickedUpAt);
        mvc.perform(withAuth(request("complete"), driver))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("COMPLETED"))
                .andExpect(jsonPath("$.availableSeats").value(1));
        CarpoolTrip completed = trips.findById(trip.getId()).orElseThrow();
        assertThat(completed.getStartedAt()).isEqualTo(startedAt);
        assertThat(completed.getCompletedAt()).isAfterOrEqualTo(pickedUpAt);
        assertThat(bookings.findById(noShowBookingId).orElseThrow().getStatus())
                .isEqualTo(CarpoolBookingStatus.CONFIRMED);
        mvc.perform(withAuth(post("/api/v1/carpool/bookings/{id}/pickup", noShowBookingId), driver))
                .andExpect(status().isConflict());
        mvc.perform(withAuth(request("complete"), driver))
                .andExpect(status().isConflict());
    }

    @Test
    void startsFullTripAndRejectsFurtherBookings() throws Exception {
        bookingService.book(trip.getId(), createPassenger().id(), bookingRequest(2));
        assertThat(trips.findById(trip.getId()).orElseThrow().getStatus()).isEqualTo(CarpoolTripStatus.FULL);
        mvc.perform(withAuth(request("start"), driver))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("IN_PROGRESS"));
        mvc.perform(withAuth(request("start"), driver))
                .andExpect(status().isConflict());
        assertThat(outcome(() -> bookingService.book(trip.getId(), createPassenger().id(),
                bookingRequest(1)))).isEqualTo("TRIP_NOT_OPEN");
    }

    @Test
    void cannotPickupOrCompleteBeforeStart() throws Exception {
        for (String action : List.of("pickup", "complete")) {
            mvc.perform(withAuth(request(action), driver))
                    .andExpect(status().isConflict())
                    .andExpect(jsonPath("$.code").value("INVALID_STATE_TRANSITION"));
        }
        assertThat(bookings.findById(booking.getId()).orElseThrow().getPickedUpAt()).isNull();
        assertThat(trips.findById(trip.getId()).orElseThrow().getCompletedAt()).isNull();
    }

    @Test
    void ownerGetsEmptyListWhenNoBookings() throws Exception {
        bookings.deleteById(booking.getId());
        mvc.perform(withAuth(request("list"), driver))
                .andExpect(status().isOk()).andExpect(jsonPath("$.length()").value(0));
    }

    @ParameterizedTest
    @ValueSource(strings = {"list", "start", "pickup", "complete"})
    void enforcesAuthenticationRoleAndTripOwnership(String action) throws Exception {
        mvc.perform(request(action)).andExpect(status().isUnauthorized());
        mvc.perform(withAuth(request(action), passenger)).andExpect(status().isForbidden());
        mvc.perform(withAuth(request(action), createAdmin())).andExpect(status().isForbidden());
        mvc.perform(withAuth(request(action), createDriver()))
                .andExpect(status().isForbidden()).andExpect(jsonPath("$.code").value("FORBIDDEN"));
        assertThat(trips.findById(trip.getId()).orElseThrow().getStatus()).isEqualTo(CarpoolTripStatus.OPEN);
        assertThat(bookings.findById(booking.getId()).orElseThrow().getStatus())
                .isEqualTo(CarpoolBookingStatus.CONFIRMED);
    }

    @Test
    void missingResourcesReturn404() throws Exception {
        for (String action : List.of("start", "complete")) {
            mvc.perform(withAuth(post("/api/v1/carpool/trips/{id}/" + action, Long.MAX_VALUE), driver))
                    .andExpect(status().isNotFound()).andExpect(jsonPath("$.code").value("NOT_FOUND"));
        }
        mvc.perform(withAuth(get("/api/v1/carpool/trips/{id}/bookings", Long.MAX_VALUE), driver))
                .andExpect(status().isNotFound());
        mvc.perform(withAuth(post("/api/v1/carpool/bookings/{id}/pickup", Long.MAX_VALUE), driver))
                .andExpect(status().isNotFound());
    }

    @RepeatedTest(5)
    void bookingRacingStartCannotReserveAfterStart() throws Exception {
        TestUser latePassenger = createPassenger();
        List<String> results = race(() -> outcome(() -> service.start(trip.getId(), driver.id())),
                () -> outcome(() -> bookingService.book(trip.getId(), latePassenger.id(),
                        bookingRequest(1))));
        assertThat(results.get(0)).isEqualTo("OK");
        assertThat(results.get(1)).isIn("OK", "TRIP_NOT_OPEN");
        CarpoolTrip updated = trips.findById(trip.getId()).orElseThrow();
        assertThat(updated.getStatus()).isEqualTo(CarpoolTripStatus.IN_PROGRESS);
        assertThat(updated.getAvailableSeats()).isEqualTo((short) (results.get(1).equals("OK") ? 1 : 2));
        assertThat(bookings.findByTrip_IdOrderByCreatedAtAsc(trip.getId()))
                .hasSize(results.get(1).equals("OK") ? 2 : 1);
        assertThat(outcome(() -> bookingService.book(trip.getId(), createPassenger().id(),
                bookingRequest(1)))).isEqualTo("TRIP_NOT_OPEN");
    }

    @RepeatedTest(5)
    void concurrentPickupOnlySucceedsOnce() throws Exception {
        service.start(trip.getId(), driver.id());
        assertThat(race(() -> outcome(() -> service.pickUp(booking.getId(), driver.id())),
                () -> outcome(() -> service.pickUp(booking.getId(), driver.id()))))
                .containsExactlyInAnyOrder("OK", "INVALID_STATE_TRANSITION");
        assertThat(bookings.findById(booking.getId()).orElseThrow().getPickedUpAt()).isNotNull();
    }

    @RepeatedTest(5)
    void pickupRacingCompletePreservesValidFinalState() throws Exception {
        service.start(trip.getId(), driver.id());
        List<String> results = race(() -> outcome(() -> service.pickUp(booking.getId(), driver.id())),
                () -> outcome(() -> service.complete(trip.getId(), driver.id())));
        assertThat(results.get(1)).isEqualTo("OK");
        assertThat(results.get(0)).isIn("OK", "INVALID_STATE_TRANSITION");
        CarpoolTrip completed = trips.findById(trip.getId()).orElseThrow();
        CarpoolBooking updated = bookings.findById(booking.getId()).orElseThrow();
        assertThat(completed.getStatus()).isEqualTo(CarpoolTripStatus.COMPLETED);
        if (results.get(0).equals("OK")) {
            assertThat(updated.getStatus()).isEqualTo(CarpoolBookingStatus.PICKED_UP);
            assertThat(updated.getPickedUpAt()).isBeforeOrEqualTo(completed.getCompletedAt());
        } else {
            assertThat(updated.getStatus()).isEqualTo(CarpoolBookingStatus.CONFIRMED);
            assertThat(updated.getPickedUpAt()).isNull();
        }
    }

    private MockHttpServletRequestBuilder request(String action) {
        return switch (action) {
            case "list" -> get("/api/v1/carpool/trips/{id}/bookings", trip.getId());
            case "pickup" -> post("/api/v1/carpool/bookings/{id}/pickup", booking.getId());
            default -> post("/api/v1/carpool/trips/{id}/" + action, trip.getId());
        };
    }

    private static CreateCarpoolBookingRequest bookingRequest(int seats) {
        return new CreateCarpoolBookingRequest(seats,
                new CarpoolLocationRequest("Cổng trường", BigDecimal.valueOf(21), BigDecimal.valueOf(105)));
    }

    private static String outcome(Runnable action) {
        try {
            action.run();
            return "OK";
        } catch (ApiException ex) {
            return ex.getCode();
        }
    }

    private static List<String> race(Callable<String> first, Callable<String> second) throws Exception {
        var pool = Executors.newFixedThreadPool(2);
        CountDownLatch ready = new CountDownLatch(2);
        CountDownLatch start = new CountDownLatch(1);
        try {
            var futures = List.of(first, second).stream().map(action -> pool.submit(() -> {
                ready.countDown();
                if (!start.await(10, TimeUnit.SECONDS)) throw new IllegalStateException("start timed out");
                return action.call();
            })).toList();
            assertThat(ready.await(10, TimeUnit.SECONDS)).isTrue();
            start.countDown();
            return List.of(futures.get(0).get(30, TimeUnit.SECONDS), futures.get(1).get(30, TimeUnit.SECONDS));
        } finally {
            pool.shutdownNow();
            pool.awaitTermination(10, TimeUnit.SECONDS);
        }
    }
}
