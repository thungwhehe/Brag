package com.example.Brag.carpool;

import static org.assertj.core.api.Assertions.assertThat;

import jakarta.validation.Validation;
import jakarta.validation.Validator;
import java.math.BigDecimal;
import org.junit.jupiter.api.Test;

class CreateCarpoolBookingRequestValidationTest {
    private final Validator validator = Validation.buildDefaultValidatorFactory().getValidator();

    @Test void validatesSeatBoundariesAndPickup() {
        CarpoolLocationRequest valid = new CarpoolLocationRequest("Điểm đón", BigDecimal.valueOf(21), BigDecimal.valueOf(105));
        assertThat(validator.validate(new CreateCarpoolBookingRequest(1, valid))).isEmpty();
        assertThat(validator.validate(new CreateCarpoolBookingRequest(8, valid))).isEmpty();
        assertThat(validator.validate(new CreateCarpoolBookingRequest(0, valid))).isNotEmpty();
        assertThat(validator.validate(new CreateCarpoolBookingRequest(9, valid))).isNotEmpty();
        assertThat(validator.validate(new CreateCarpoolBookingRequest(1, null))).isNotEmpty();
        assertThat(validator.validate(new CreateCarpoolBookingRequest(1,
                new CarpoolLocationRequest("", BigDecimal.valueOf(91), BigDecimal.ZERO)))).isNotEmpty();
    }
}
