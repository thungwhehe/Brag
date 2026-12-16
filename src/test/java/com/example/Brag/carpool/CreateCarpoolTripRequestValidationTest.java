package com.example.Brag.carpool;

import static org.assertj.core.api.Assertions.assertThat;

import jakarta.validation.ConstraintViolation;
import jakarta.validation.Validation;
import jakarta.validation.Validator;
import jakarta.validation.ValidatorFactory;
import java.math.BigDecimal;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Set;
import java.util.stream.Collectors;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

/** Phân tích giá trị biên cho luật đăng chuyến ghép (FR-18). Không dựng Spring context. */
class CreateCarpoolTripRequestValidationTest {

    private static final Clock CLOCK = Clock.fixed(Instant.parse("2026-11-20T08:00:00Z"), ZoneOffset.UTC);
    private static ValidatorFactory factory;
    private static Validator validator;

    @BeforeAll
    static void init() {
        factory = Validation.buildDefaultValidatorFactory();
        validator = factory.usingContext().clockProvider(() -> CLOCK).getValidator();
    }

    @AfterAll
    static void close() {
        factory.close();
    }

    @Test
    void validRequest_hasNoViolation() {
        assertThat(invalidFields(request(inMinutes(31), 3, 120_000L))).isEmpty();
    }

    @Test
    void departure_exactly30MinutesAhead_isValid() {
        assertThat(invalidFields(request(inMinutes(30), 3, 120_000L))).isEmpty();
        assertThat(invalidFields(request(inMinutes(30).minusSeconds(1), 3, 120_000L)))
                .containsExactly("departureTime");
    }

    @Test
    void departure_lessThan30MinutesAhead_isInvalid() {
        assertThat(invalidFields(request(inMinutes(29), 3, 120_000L))).containsExactly("departureTime");
    }

    @Test
    void departure_inThePast_isInvalid() {
        assertThat(invalidFields(request(inMinutes(-60), 3, 120_000L))).containsExactly("departureTime");
    }

    @Test
    void departure_violation_hasVietnameseMessage() {
        Set<ConstraintViolation<CreateCarpoolTripRequest>> violations =
                validator.validate(request(inMinutes(10), 3, 120_000L));
        assertThat(violations).extracting(ConstraintViolation::getMessage)
                .containsExactly("Giờ khởi hành phải sau hiện tại ít nhất 30 phút");
    }

    @Test
    void departure_null_isInvalid() {
        assertThat(invalidFields(request(null, 3, 120_000L))).containsExactly("departureTime");
    }

    // Số chỗ: biên 1 và 8 (ck_trip_total_seats)
    @ParameterizedTest
    @ValueSource(ints = {1, 8})
    void totalSeats_onBoundary_isValid(int seats) {
        assertThat(invalidFields(request(inMinutes(31), seats, 120_000L))).isEmpty();
    }

    @ParameterizedTest
    @ValueSource(ints = {0, 9})
    void totalSeats_outsideBoundary_isInvalid(int seats) {
        assertThat(invalidFields(request(inMinutes(31), seats, 120_000L))).containsExactly("totalSeats");
    }

    // Giá: 0 hợp lệ (chuyến miễn phí), âm không hợp lệ (ck_trip_price)
    @Test
    void pricePerSeat_zero_isValid() {
        assertThat(invalidFields(request(inMinutes(31), 3, 0L))).isEmpty();
    }

    @Test
    void pricePerSeat_negative_isInvalid() {
        assertThat(invalidFields(request(inMinutes(31), 3, -1L))).containsExactly("pricePerSeat");
    }

    // Tọa độ lồng trong origin/destination: field báo theo đường dẫn đầy đủ
    @Test
    void originLatitude_outOfRange_isInvalid() {
        CreateCarpoolTripRequest request = new CreateCarpoolTripRequest(
                new CarpoolLocationRequest("Bách khoa", new BigDecimal("90.1"), new BigDecimal("105.843")),
                noiBai(), inMinutes(31), 3, 120_000L);
        assertThat(invalidFields(request)).containsExactly("origin.lat");
    }

    @Test
    void destinationText_blank_isInvalid() {
        CreateCarpoolTripRequest request = new CreateCarpoolTripRequest(
                bachKhoa(),
                new CarpoolLocationRequest(" ", new BigDecimal("21.2212"), new BigDecimal("105.8072")),
                inMinutes(31), 3, 120_000L);
        assertThat(invalidFields(request)).containsExactly("destination.text");
    }

    private static Instant inMinutes(long minutes) {
        return CLOCK.instant().plus(Duration.ofMinutes(minutes));
    }

    private static CarpoolLocationRequest bachKhoa() {
        return new CarpoolLocationRequest("Đại học Bách khoa Hà Nội", new BigDecimal("21.005"), new BigDecimal("105.843"));
    }

    private static CarpoolLocationRequest noiBai() {
        return new CarpoolLocationRequest("Sân bay Nội Bài", new BigDecimal("21.2212"), new BigDecimal("105.8072"));
    }

    private static CreateCarpoolTripRequest request(Instant departure, Integer seats, Long price) {
        return new CreateCarpoolTripRequest(bachKhoa(), noiBai(), departure, seats, price);
    }

    private Set<String> invalidFields(CreateCarpoolTripRequest request) {
        return validator.validate(request).stream()
                .map(v -> v.getPropertyPath().toString())
                .collect(Collectors.toSet());
    }
}
