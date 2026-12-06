package com.example.Brag.notification;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.support.IntegrationTestBase;
import java.lang.reflect.Type;
import java.util.Map;
import java.util.concurrent.BlockingQueue;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.http.MediaType;
import org.springframework.messaging.converter.JacksonJsonMessageConverter;
import org.springframework.messaging.simp.stomp.StompFrameHandler;
import org.springframework.messaging.simp.stomp.StompHeaders;
import org.springframework.messaging.simp.stomp.StompSession;
import org.springframework.messaging.simp.stomp.StompSessionHandlerAdapter;
import org.springframework.web.socket.WebSocketHttpHeaders;
import org.springframework.web.socket.client.standard.StandardWebSocketClient;
import org.springframework.web.socket.messaging.WebSocketStompClient;

/** App đang kết nối STOMP nhận NOTIFICATION_CREATED ở /user/queue/notifications (STOMP.md mục 4.4). */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
class NotificationStompIT extends IntegrationTestBase {

    @LocalServerPort
    private int port;

    @Test
    @SuppressWarnings("unchecked")
    void driverReceivesNotificationCreatedWhenApproved() throws Exception {
        TestUser admin = createAdmin();
        TestUser driver = createUnapprovedDriver();

        WebSocketStompClient client = new WebSocketStompClient(new StandardWebSocketClient());
        client.setMessageConverter(new JacksonJsonMessageConverter());
        StompHeaders connect = new StompHeaders();
        connect.add("Authorization", driver.bearer());
        StompSession session = client.connectAsync("ws://localhost:" + port + "/ws", new WebSocketHttpHeaders(),
                connect, new StompSessionHandlerAdapter() { }).get(5, TimeUnit.SECONDS);
        BlockingQueue<Map<String, Object>> received = new LinkedBlockingQueue<>();
        StompSession.Subscription subscription = session.subscribe("/user/queue/notifications", new StompFrameHandler() {
            @Override
            public Type getPayloadType(StompHeaders headers) {
                return Map.class;
            }

            @Override
            public void handleFrame(StompHeaders headers, Object payload) {
                received.add((Map<String, Object>) payload);
            }
        });
        // Đợi ngắn để broker xử lý xong SUBSCRIBE trước khi phát thông báo
        assertThat(subscription.getSubscriptionId()).isNotBlank();
        Thread.sleep(300);

        mvc.perform(withAuth(patch("/api/v1/admin/drivers/{id}/approval", driver.id())
                        .contentType(MediaType.APPLICATION_JSON).content("{\"approved\":true}"), admin))
                .andExpect(status().isOk());

        Map<String, Object> message = received.poll(5, TimeUnit.SECONDS);
        assertThat(message).isNotNull();
        assertThat(message).containsEntry("type", "NOTIFICATION_CREATED").containsEntry("version", 1)
                .containsKeys("id", "sentAt");
        Map<String, Object> payload = (Map<String, Object>) message.get("payload");
        assertThat(payload).containsEntry("type", "DRIVER_APPROVED").containsEntry("read", false)
                .containsEntry("refType", "DRIVER_PROFILE");
        assertThat(((Number) payload.get("refId")).longValue()).isEqualTo(driver.id());
        session.disconnect();
    }
}
