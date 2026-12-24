package co.edu.konradlorenz.kapp.notification.push;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

class NoopPushSenderTest {

    @Test
    @DisplayName("with no provider configured the adapter sends nothing and says it skipped")
    void sendsNothing() {
        var outcome = new NoopPushSender().send("ANDROID", "a-token",
                new PushMessage("n1", "Titulo", "Cuerpo", "PROFILE", null));
        assertThat(outcome).isEqualTo(PushSender.Outcome.SKIPPED);
    }
}
