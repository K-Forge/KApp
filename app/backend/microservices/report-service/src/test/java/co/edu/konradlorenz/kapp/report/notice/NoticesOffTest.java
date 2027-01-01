package co.edu.konradlorenz.kapp.report.notice;

import co.edu.konradlorenz.kapp.report.AbstractReportTest;
import org.bson.Document;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

import static org.assertj.core.api.Assertions.assertThat;

/** With no address of notification-service, which is how the service starts, nothing is queued. */
class NoticesOffTest extends AbstractReportTest {

    @Autowired
    private NotificationOutbox outbox;

    @Test
    @DisplayName("with no address nothing is written and no queue grows")
    void offByDefault() {
        cleanData();

        outbox.add("event-1", ANA, new Notice("REPORT_RESOLVED", "t", "b", "REPORT", "r-1"));

        assertThat(outbox.enabled()).isFalse();
        assertThat(mongoTemplate.getCollection("notificationOutbox").countDocuments(new Document())).isZero();
    }
}
