package com.example.Brag.carpool;

import jakarta.validation.Constraint;
import jakarta.validation.ConstraintValidator;
import jakarta.validation.ConstraintValidatorContext;
import jakarta.validation.Payload;
import java.lang.annotation.Documented;
import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;
import java.time.Duration;
import java.time.Instant;

/**
 * Thời điểm phải cách hiện tại ít nhất {@code minutes} phút. Null được coi là hợp lệ (để @NotNull báo).
 * Dùng annotation thay vì kiểm tra trong Service để lỗi trả về có details[].field như Postman.
 */
@Documented
@Constraint(validatedBy = MinLeadTime.Validator.class)
@Target({ElementType.FIELD, ElementType.RECORD_COMPONENT, ElementType.PARAMETER})
@Retention(RetentionPolicy.RUNTIME)
public @interface MinLeadTime {

    long minutes();

    String message();

    Class<?>[] groups() default {};

    Class<? extends Payload>[] payload() default {};

    class Validator implements ConstraintValidator<MinLeadTime, Instant> {

        private Duration lead;

        @Override
        public void initialize(MinLeadTime annotation) {
            lead = Duration.ofMinutes(annotation.minutes());
        }

        @Override
        public boolean isValid(Instant value, ConstraintValidatorContext context) {
            return value == null || !value.isBefore(context.getClockProvider().getClock().instant().plus(lead));
        }
    }
}
