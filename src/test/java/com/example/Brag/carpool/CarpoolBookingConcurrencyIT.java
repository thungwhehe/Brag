package com.example.Brag.carpool;

import static org.assertj.core.api.Assertions.assertThat;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.RepeatedTest;
import org.junit.jupiter.api.Tag;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;

/** PostgreSQL thật: 5 hành khách cùng đặt chuyến còn 2 chỗ, lặp 20 lần. */
@Tag("integration")
@SpringBootTest
class CarpoolBookingConcurrencyIT {
    @Autowired CarpoolBookingService service;
    @Autowired CarpoolTripRepository trips;
    @Autowired CarpoolBookingRepository bookings;
    @Autowired UserRepository users;

    @RepeatedTest(20)
    void onlyTwoOfFiveConcurrentBookingsSucceed() throws Exception {
        String run = UUID.randomUUID().toString();
        List<User> people = new ArrayList<>();
        User driver = users.save(new User("d-" + run + "@test.local", "x", "Driver", "0900000000", Role.DRIVER));
        CarpoolTrip trip = trips.save(new CarpoolTrip(driver.getId(), "Đi", 21, 105, "Đến", 22, 106,
                Instant.now().plusSeconds(3600), (short) 2, 100));
        ExecutorService pool = Executors.newFixedThreadPool(5);
        try {
            for (int i = 0; i < 5; i++) {
                people.add(users.save(new User("p" + i + "-" + run + "@test.local", "x", "Passenger", "0900000000", Role.PASSENGER)));
            }
            CountDownLatch ready = new CountDownLatch(5);
            CountDownLatch start = new CountDownLatch(1);
            List<Future<String>> results = new ArrayList<>();
            for (User passenger : people) {
                results.add(pool.submit(() -> {
                    ready.countDown();
                    if (!start.await(10, TimeUnit.SECONDS)) throw new IllegalStateException("start timed out");
                    try {
                        service.book(trip.getId(), passenger.getId(), CarpoolBookingServiceTest.request(1));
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
            assertThat(outcomes).containsExactlyInAnyOrder("OK", "OK", "TRIP_NOT_OPEN", "TRIP_NOT_OPEN", "TRIP_NOT_OPEN");
            CarpoolTrip updated = trips.findById(trip.getId()).orElseThrow();
            assertThat(updated.getAvailableSeats()).isZero();
            assertThat(updated.getStatus()).isEqualTo(CarpoolTripStatus.FULL);
            assertThat(bookings.findByTrip_IdOrderByCreatedAtAsc(trip.getId())).hasSize(2);
        } finally {
            pool.shutdownNow();
            pool.awaitTermination(30, TimeUnit.SECONDS);
            bookings.deleteAll(bookings.findByTrip_IdOrderByCreatedAtAsc(trip.getId()));
            trips.deleteById(trip.getId());
            users.deleteAll(people);
            users.delete(driver);
        }
    }
}
