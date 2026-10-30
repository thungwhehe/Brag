package com.example.Brag.auth.dto;

import static org.assertj.core.api.Assertions.assertThat;

import jakarta.validation.ConstraintViolation;
import jakarta.validation.Validation;
import jakarta.validation.Validator;
import jakarta.validation.ValidatorFactory;
import java.util.Set;
import java.util.stream.Collectors;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

/** Phân tích giá trị biên cho luật đăng ký (FR-01, NFR-04). Không dựng Spring context. */
class RegisterRequestValidationTest {

    private static ValidatorFactory factory;
    private static Validator validator;

    @BeforeAll
    static void init() {
        factory = Validation.buildDefaultValidatorFactory();
        validator = factory.getValidator();
    }

    @AfterAll
    static void close() {
        factory.close();
    }

    @Test
    void validRequest_hasNoViolation() {
        assertThat(invalidFields(withPassword("Brag@123"))).isEmpty();
    }

    // Mật khẩu: biên dưới 8, biên trên 64
    @ParameterizedTest
    @ValueSource(strings = {"Abcdef1", ""})          // 7 ký tự, rỗng
    void password_tooShort_isInvalid(String password) {
        assertThat(invalidFields(withPassword(password))).containsExactly("password");
    }

    @ParameterizedTest
    @ValueSource(ints = {8, 64})
    void password_atBoundary_isValid(int length) {
        assertThat(invalidFields(withPassword("a1" + "x".repeat(length - 2)))).isEmpty();
    }

    @Test
    void password_65Chars_isInvalid() {
        assertThat(invalidFields(withPassword("a1" + "x".repeat(63)))).containsExactly("password");
    }

    @ParameterizedTest
    @ValueSource(strings = {"abcdefgh", "12345678"})  // thiếu số, thiếu chữ
    void password_withoutLetterOrDigit_isInvalid(String password) {
        assertThat(invalidFields(withPassword(password))).containsExactly("password");
    }

    // Số điện thoại: đúng 10 chữ số, bắt đầu bằng 0
    @ParameterizedTest
    @ValueSource(strings = {"098765432", "09876543210", "1987654321", "09876543a1"})
    void phone_invalid(String phone) {
        assertThat(invalidFields(new RegisterRequest("a@brag.local", "Brag@123", "Khách", phone)))
                .containsExactly("phone");
    }

    // Họ tên: 2 đến 100 ký tự
    @Test
    void fullName_boundaries() {
        assertThat(invalidFields(withName("A"))).containsExactly("fullName");
        assertThat(invalidFields(withName("An"))).isEmpty();
        assertThat(invalidFields(withName("x".repeat(100)))).isEmpty();
        assertThat(invalidFields(withName("x".repeat(101)))).containsExactly("fullName");
    }

    @Test
    void email_badFormat_isInvalid() {
        assertThat(invalidFields(new RegisterRequest("khong-phai-email", "Brag@123", "Khách", "0987654321")))
                .containsExactly("email");
    }

    private static RegisterRequest withPassword(String password) {
        return new RegisterRequest("a@brag.local", password, "Khách Mới", "0987654321");
    }

    private static RegisterRequest withName(String name) {
        return new RegisterRequest("a@brag.local", "Brag@123", name, "0987654321");
    }

    private static Set<String> invalidFields(RegisterRequest request) {
        return validator.validate(request).stream()
                .map(ConstraintViolation::getPropertyPath)
                .map(Object::toString)
                .collect(Collectors.toSet());
    }
}
