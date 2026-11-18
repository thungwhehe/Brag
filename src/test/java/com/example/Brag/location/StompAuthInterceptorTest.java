package com.example.Brag.location;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import com.example.Brag.auth.security.AuthUser;
import com.example.Brag.auth.security.JwtService;
import com.example.Brag.auth.security.JwtService.JwtClaims;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import java.security.Principal;
import java.util.Optional;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpHeaders;
import org.springframework.messaging.Message;
import org.springframework.messaging.MessageChannel;
import org.springframework.messaging.MessageDeliveryException;
import org.springframework.messaging.simp.stomp.StompCommand;
import org.springframework.messaging.simp.stomp.StompHeaderAccessor;
import org.springframework.messaging.support.MessageBuilder;

/** Unit test cho việc xác thực JWT ở frame CONNECT, không dựng Spring context. */
class StompAuthInterceptorTest {

    private final JwtService jwtService = mock(JwtService.class);
    private final UserRepository userRepository = mock(UserRepository.class);
    private final MessageChannel channel = mock(MessageChannel.class);

    private final StompAuthInterceptor interceptor = new StompAuthInterceptor(jwtService, userRepository);

    @Test
    void validToken_setsPrincipalWithUserIdAndRoleFromDatabase() {
        when(jwtService.parse("good-token")).thenReturn(Optional.of(new JwtClaims(7L, Role.ADMIN)));
        givenUser(7L, Role.PASSENGER, true);

        Principal principal = preSend(connect("Bearer good-token")).getUser();

        assertThat(principal).isInstanceOf(AuthUser.class);
        assertThat(principal.getName()).isEqualTo("7");
        assertThat(((AuthUser) principal).role()).isEqualTo(Role.PASSENGER);
    }

    @Test
    void missingAuthorizationHeader_rejectsConnect() {
        assertThatThrownBy(() -> preSend(connect(null)))
                .isInstanceOf(MessageDeliveryException.class)
                .hasMessageContaining("Thiếu token");
    }

    @Test
    void malformedAuthorizationHeader_rejectsConnect() {
        assertThatThrownBy(() -> preSend(connect("Basic abc")))
                .isInstanceOf(MessageDeliveryException.class)
                .hasMessageContaining("Thiếu token");
    }

    @Test
    void invalidOrExpiredToken_rejectsConnect() {
        when(jwtService.parse("bad-token")).thenReturn(Optional.empty());

        assertThatThrownBy(() -> preSend(connect("Bearer bad-token")))
                .isInstanceOf(MessageDeliveryException.class)
                .hasMessageContaining("không hợp lệ");
    }

    @Test
    void unknownUser_rejectsConnect() {
        when(jwtService.parse("token")).thenReturn(Optional.of(new JwtClaims(99L, Role.DRIVER)));
        when(userRepository.findById(99L)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> preSend(connect("Bearer token")))
                .isInstanceOf(MessageDeliveryException.class)
                .hasMessageContaining("không hợp lệ");
    }

    @Test
    void lockedAccount_rejectsConnect() {
        when(jwtService.parse("token")).thenReturn(Optional.of(new JwtClaims(3L, Role.PASSENGER)));
        givenUser(3L, Role.PASSENGER, false);

        assertThatThrownBy(() -> preSend(connect("Bearer token")))
                .isInstanceOf(MessageDeliveryException.class)
                .hasMessageContaining("bị khóa");
    }

    @Test
    void nonConnectFrame_passesThroughWithoutAuthentication() {
        StompHeaderAccessor accessor = StompHeaderAccessor.create(StompCommand.SUBSCRIBE);
        accessor.setLeaveMutable(true);
        Message<byte[]> message = MessageBuilder.createMessage(new byte[0], accessor.getMessageHeaders());

        Message<?> result = interceptor.preSend(message, channel);

        assertThat(result).isSameAs(message);
        assertThat(StompHeaderAccessor.wrap(result).getUser()).isNull();
    }

    private StompHeaderAccessor preSend(Message<byte[]> message) {
        return StompHeaderAccessor.wrap(interceptor.preSend(message, channel));
    }

    private Message<byte[]> connect(String authorizationHeader) {
        StompHeaderAccessor accessor = StompHeaderAccessor.create(StompCommand.CONNECT);
        if (authorizationHeader != null) {
            accessor.setNativeHeader(HttpHeaders.AUTHORIZATION, authorizationHeader);
        }
        accessor.setLeaveMutable(true);
        return MessageBuilder.createMessage(new byte[0], accessor.getMessageHeaders());
    }

    private void givenUser(Long id, Role role, boolean active) {
        User user = new User("u" + id + "@brag.local", "hash", "Người dùng " + id, "0900000000", role);
        user.setId(id);
        user.setActive(active);
        when(userRepository.findById(id)).thenReturn(Optional.of(user));
    }
}
