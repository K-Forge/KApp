package co.edu.konradlorenz.kapp.lostandfound.notice;

import co.edu.konradlorenz.kapp.lostandfound.domain.ItemStatus;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

import static org.assertj.core.api.Assertions.assertThat;

/** With no notification-service address (the default) nothing is written, queued or sent, and nothing fails. */
class NoticesOffTest extends AbstractNoticeTest {

    @Autowired
    private NotificationDispatcher dispatcher;

    @Autowired
    private NotificationOutbox notificationOutbox;

    @Test
    @DisplayName("every decision works and leaves no message, and the dispatcher has nothing to do")
    void nothingIsQueued() throws Exception {
        item("it-1", ItemStatus.IN_STORAGE);
        claim("c-1", "it-1", ANA, "PENDING", 1);
        claim("c-2", "it-1", LUIS, "PENDING", 1);

        assertThat(notificationOutbox.enabled()).isFalse();
        assertThat(act("c-1", "confirm", reception()).getResponse().getStatus()).isEqualTo(200);
        assertThat(act("c-2", "reject", reception()).getResponse().getStatus()).isEqualTo(200);
        assertThat(act("c-1", "release", reception()).getResponse().getStatus()).isEqualTo(200);

        assertThat(outbox()).isEmpty();
        assertThat(dispatcher.runOnce()).isZero();
    }
}
