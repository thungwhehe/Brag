package com.example.Brag.notification;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.doThrow;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.example.Brag.admin.AdminDriverService;
import com.example.Brag.support.IntegrationTestBase;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.transaction.support.TransactionTemplate;

/** Các ca lỗi của Notification trong kế hoạch test TV1: rollback, và push lỗi không làm hỏng nghiệp vụ. */
class NotificationFailureIT extends IntegrationTestBase {

    @MockitoBean private PushSender pushSender;
    @Autowired private AdminDriverService adminDriverService;
    @Autowired private TransactionTemplate transactionTemplate;
    @Autowired private JdbcTemplate jdbc;

    @Test
    void rolledBackApproval_createsNoNotification() {
        TestUser driver = createUnapprovedDriver();

        transactionTemplate.executeWithoutResult(tx -> {
            adminDriverService.setApproval(driver.id(), true);
            tx.setRollbackOnly();
        });

        assertThat(driverProfileRepository.findById(driver.id()).orElseThrow().isApproved()).isFalse();
        assertThat(countFor(driver)).isZero();
    }

    @Test
    void pushFailure_doesNotBreakApprovalAndKeepsInAppNotification() throws Exception {
        doThrow(new IllegalStateException("FCM down")).when(pushSender)
                .send(any(), any(), any(), any(), any());
        TestUser admin = createAdmin();
        TestUser driver = createUnapprovedDriver();

        mvc.perform(withAuth(patch("/api/v1/admin/drivers/{id}/approval", driver.id())
                        .contentType(MediaType.APPLICATION_JSON).content("{\"approved\":true}"), admin))
                .andExpect(status().isOk());

        assertThat(driverProfileRepository.findById(driver.id()).orElseThrow().isApproved()).isTrue();
        assertThat(countFor(driver)).isEqualTo(1);
    }

    private int countFor(TestUser user) {
        return jdbc.queryForObject("SELECT count(*) FROM notifications WHERE user_id = ?", Integer.class, user.id());
    }
}
