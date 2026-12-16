package com.example.Brag.carpool;

import static org.assertj.core.api.Assertions.assertThat;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.support.IntegrationTestBase;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.RepeatedTest;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.jdbc.core.JdbcTemplate;

/** PostgreSQL thật: 5 hành khách cùng đặt chuyến còn 2 hoặc 3 chỗ, lặp 20 lần mỗi ca. */
class CarpoolBookingConcurrencyIT extends IntegrationTestBase {
    @Autowired CarpoolBookingService service;
    @Autowired CarpoolTripRepository trips;
    @Autowired CarpoolBookingRepository bookings;
    @Autowired JdbcTemplate jdbc;

    @RepeatedTest(20)
    void onlyTwoOfFiveConcurrentBookingsSucceed() throws Exception {
        verifyConcurrentBookings(2);
    }

    @RepeatedTest(20)
    void onlyThreeOfFiveConcurrentBookingsSucceed() throws Exception {
        verifyConcurrentBookings(3);
    }

    private void verifyConcurrentBookings(int seats) throws Exception {
        List<TestUser> people = new ArrayList<>();
        TestUser driver = createDriver();
        CarpoolTrip trip = trips.save(new CarpoolTrip(driver.id(), "Đi", 21, 105, "Đến", 22, 106,
                Instant.now().plusSeconds(3600), (short) seats, 100));
        ExecutorService pool = Executors.newFixedThreadPool(5);
        try {
            for (int i = 0; i < 5; i++) {
                people.add(createPassenger());
            }
            CountDownLatch ready = new CountDownLatch(5);
            CountDownLatch start = new CountDownLatch(1);
            List<Future<String>> results = new ArrayList<>();
            for (TestUser passenger : people) {
                results.add(pool.submit(() -> {
                    ready.countDown();
                    if (!start.await(10, TimeUnit.SECONDS)) throw new IllegalStateException("start timed out");
                    try {
                        service.book(trip.getId(), passenger.id(), CarpoolBookingServiceTest.request(1));
                        return "OK";
                    } catch (ApiException ex) {
                        return ex.getCode();
                    }
                }));
            }
            assertThat(ready.await(10, TimeUnit.SECONDS)).isTrue();
            start.countDown();
            List<String> outcomes = new ArrayList<>();
            for (Future<String> result : results) outcomes.add(result.get(30, TimeUnit.SECONDS));
            assertThat(outcomes).filteredOn("OK"::equals).hasSize(seats);
            assertThat(outcomes).filteredOn("TRIP_NOT_OPEN"::equals).hasSize(5 - seats);
            CarpoolTrip updated = trips.findById(trip.getId()).orElseThrow();
            assertThat(updated.getAvailableSeats()).isZero();
            assertThat(updated.getStatus()).isEqualTo(CarpoolTripStatus.FULL);
            assertThat(bookings.findByTrip_IdOrderByCreatedAtAsc(trip.getId())).hasSize(seats);
        } finally {
            pool.shutdownNow();
            pool.awaitTermination(30, TimeUnit.SECONDS);
            bookings.deleteAll(bookings.findByTrip_IdOrderByCreatedAtAsc(trip.getId()));
            trips.deleteById(trip.getId());
            // Đặt chỗ thành công sinh thông báo cho khách và tài xế (FR-30), xóa trước khi xóa user
            people.forEach(p -> jdbc.update("DELETE FROM notifications WHERE user_id = ?", p.id()));
            jdbc.update("DELETE FROM notifications WHERE user_id = ?", driver.id());
            userRepository.deleteAllById(people.stream().map(TestUser::id).toList());
            driverProfileRepository.deleteById(driver.id());
            userRepository.deleteById(driver.id());
        }
    }
}
