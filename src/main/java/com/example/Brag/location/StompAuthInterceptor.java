package com.example.Brag.location;

import com.example.Brag.auth.security.AuthUser;
import com.example.Brag.auth.security.JwtService;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import java.util.Optional;
import org.springframework.http.HttpHeaders;
import org.springframework.messaging.Message;
import org.springframework.messaging.MessageChannel;
import org.springframework.messaging.MessageDeliveryException;
import org.springframework.messaging.simp.stomp.StompCommand;
import org.springframework.messaging.simp.stomp.StompHeaderAccessor;
import org.springframework.messaging.support.ChannelInterceptor;
import org.springframework.messaging.support.MessageHeaderAccessor;
import org.springframework.stereotype.Component;

/**
 * Xác thực JWT ở frame CONNECT của STOMP (docs/contracts/STOMP.md mục 1).
 *
 * <p>Đọc header {@code Authorization: Bearer <token>}, dùng lại {@link JwtService#parse(String)}
 * thay vì tự parse token. Token sai chữ ký, hết hạn hoặc sai định dạng thì parse trả rỗng và
 * CONNECT bị từ chối.
 *
 * <p>Giống {@code JwtAuthFilter}: nạp user từ DB để lấy vai trò mới nhất và chặn tài khoản đã bị
 * khóa. Nếu chỉ tin claim trong token thì user bị Admin khóa vẫn kết nối được tới khi token hết hạn.
 * Principal gán là {@link AuthUser}, có {@code getName()} trả userId, khớp hợp đồng
 * "Principal name = userId" nên {@code convertAndSendToUser(userId, ...)} chạy đúng.
 */
@Component
public class StompAuthInterceptor implements ChannelInterceptor {

    private static final String BEARER_PREFIX = "Bearer ";

    private final JwtService jwtService;
    private final UserRepository userRepository;

    public StompAuthInterceptor(JwtService jwtService, UserRepository userRepository) {
        this.jwtService = jwtService;
        this.userRepository = userRepository;
    }

    @Override
    public Message<?> preSend(Message<?> message, MessageChannel channel) {
        StompHeaderAccessor accessor = MessageHeaderAccessor.getAccessor(message, StompHeaderAccessor.class);
        if (accessor == null || !StompCommand.CONNECT.equals(accessor.getCommand())) {
            return message;
        }

        String header = accessor.getFirstNativeHeader(HttpHeaders.AUTHORIZATION);
        if (header == null || !header.startsWith(BEARER_PREFIX)) {
            throw new MessageDeliveryException(message, "Thiếu token xác thực trong frame CONNECT");
        }

        Optional<User> user = jwtService.parse(header.substring(BEARER_PREFIX.length()).trim())
                .flatMap(claims -> userRepository.findById(claims.userId()));
        if (user.isEmpty()) {
            throw new MessageDeliveryException(message, "Token không hợp lệ hoặc đã hết hạn");
        }

        User u = user.get();
        if (!u.isActive()) {
            throw new MessageDeliveryException(message, "Tài khoản đã bị khóa");
        }

        accessor.setUser(new AuthUser(u.getId(), u.getEmail(), u.getRole()));
        return message;
    }
}
