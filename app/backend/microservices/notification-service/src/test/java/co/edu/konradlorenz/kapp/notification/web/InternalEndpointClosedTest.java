package co.edu.konradlorenz.kapp.notification.web;

import co.edu.konradlorenz.kapp.notification.AbstractNotificationTest;
import co.edu.konradlorenz.kapp.notification.domain.StoredNotification;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.http.MediaType;
import org.springframework.test.context.TestPropertySource;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** With no token configured, the internal endpoint is closed to everyone: an unset secret is not "no check". */
@TestPropertySource(properties = "kapp.internal.token=")
class InternalEndpointClosedTest extends AbstractNotificationTest {

    @Test
    @DisplayName("with no token configured, every call is 401, even one that sends a header or an empty one")
    void closedWhenUnset() throws Exception {
        String content = InternalNotificationTest.body("closed-1", ANA, "ROLE_CHANGED", "Tu rol cambió");
        for (String header : new String[] {null, "", "anything", INTERNAL_TOKEN}) {
            var request = post("/internal/notifications").contentType(MediaType.APPLICATION_JSON).content(content);
            if (header != null) {
                request = request.header("X-Internal-Token", header);
            }
            mockMvc.perform(request).andExpect(status().isUnauthorized());
        }
        assertThat(mongoTemplate.count(new Query(), StoredNotification.class)).isZero();
    }
}
