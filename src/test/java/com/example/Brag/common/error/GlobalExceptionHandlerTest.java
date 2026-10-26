package com.example.Brag.common.error;

import static org.assertj.core.api.Assertions.assertThat;

import java.lang.reflect.Method;
import org.junit.jupiter.api.Test;
import org.springframework.core.MethodParameter;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.validation.BeanPropertyBindingResult;
import org.springframework.validation.FieldError;
import org.springframework.web.bind.MethodArgumentNotValidException;

/** Unit test thuần, không dựng Spring context: kiểm tra định dạng lỗi chung. */
class GlobalExceptionHandlerTest {

    private final GlobalExceptionHandler handler = new GlobalExceptionHandler();

    @Test
    void apiException_keepsStatusCodeMessageAndPath() {
        MockHttpServletRequest request = new MockHttpServletRequest("POST", "/api/v1/rides");

        ResponseEntity<ErrorResponse> response = handler.handleApi(
                ApiException.conflict(ErrorCodes.ACTIVE_RIDE_EXISTS, "Bạn đang có một chuyến chưa kết thúc"),
                request);

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.CONFLICT);
        ErrorResponse body = response.getBody();
        assertThat(body).isNotNull();
        assertThat(body.status()).isEqualTo(409);
        assertThat(body.code()).isEqualTo("ACTIVE_RIDE_EXISTS");
        assertThat(body.message()).isEqualTo("Bạn đang có một chuyến chưa kết thúc");
        assertThat(body.path()).isEqualTo("/api/v1/rides");
        assertThat(body.details()).isEmpty();
        assertThat(body.timestamp()).isNotNull();
    }

    @Test
    void notFoundFactory_usesNotFoundCode() {
        ResponseEntity<ErrorResponse> response = handler.handleApi(
                ApiException.notFound("Không tìm thấy chuyến"),
                new MockHttpServletRequest("GET", "/api/v1/rides/999"));

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.NOT_FOUND);
        assertThat(response.getBody().code()).isEqualTo(ErrorCodes.NOT_FOUND);
    }

    @Test
    void validationError_listsEveryInvalidField() throws Exception {
        BeanPropertyBindingResult bindingResult = new BeanPropertyBindingResult(new Object(), "registerRequest");
        bindingResult.addError(new FieldError("registerRequest", "password", "Mật khẩu phải từ 8 ký tự, có chữ và số"));
        bindingResult.addError(new FieldError("registerRequest", "phone", "Số điện thoại phải gồm 10 chữ số"));
        Method method = GlobalExceptionHandlerTest.class.getDeclaredMethod("sampleEndpoint", Object.class);
        MethodArgumentNotValidException ex =
                new MethodArgumentNotValidException(new MethodParameter(method, 0), bindingResult);

        ResponseEntity<ErrorResponse> response = handler.handleValidation(
                ex, new MockHttpServletRequest("POST", "/api/v1/auth/register"));

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.BAD_REQUEST);
        ErrorResponse body = response.getBody();
        assertThat(body.code()).isEqualTo(ErrorCodes.VALIDATION_ERROR);
        assertThat(body.details())
                .extracting(ErrorResponse.FieldViolation::field)
                .containsExactly("password", "phone");
    }

    @Test
    void unexpectedException_returns500WithoutLeakingInternalMessage() {
        ResponseEntity<ErrorResponse> response = handler.handleUnexpected(
                new IllegalStateException("SQL: password=secret"),
                new MockHttpServletRequest("GET", "/api/v1/rides/current"));

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.INTERNAL_SERVER_ERROR);
        assertThat(response.getBody().code()).isEqualTo(ErrorCodes.INTERNAL_ERROR);
        assertThat(response.getBody().message()).doesNotContain("secret");
    }

    @SuppressWarnings("unused")
    private void sampleEndpoint(Object body) {
        // chỉ để tạo MethodParameter cho MethodArgumentNotValidException
    }
}
