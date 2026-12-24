package co.edu.konradlorenz.kapp.user.notice;

import co.edu.konradlorenz.kapp.common.feign.InternalTokenInterceptor;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * With no notification-service address, which is how every server that already exists starts, a
 * change of roles works as it always did: nothing is written to the outbox, nothing is sent and
 * nothing fails. This context sets no property for it.
 */
class OutboxOffTest extends AbstractOutboxTest {

    @Autowired
    private NotificationOutbox outbox;

    @Autowired
    private NotificationDispatcher dispatcher;

    @Test
    @DisplayName("with no address configured the outbox is off, and the dispatcher does nothing")
    void off() {
        assertThat(outbox.enabled()).isFalse();
        assertThat(dispatcher.runOnce()).isZero();
    }

    @Test
    @DisplayName("auth-service changing a role and a permission still works, and leaves nothing in the outbox")
    void roleChangeWritesNothing() throws Exception {
        save(professor("p-1", "laura.gomez@konradlorenz.edu.co", "Laura", "Gómez"));

        changeRoles("p-1", "ROLE_STAFF", "ROLE_ADMIN");

        assertThat(reload("p-1").roles()).extracting(Enum::name).containsExactly("ROLE_STAFF", "ROLE_ADMIN");
        assertThat(outbox()).isEmpty();
    }

    @Test
    @DisplayName("a sign-in that changes the roles through the upsert works too, and writes nothing")
    void upsertWritesNothing() throws Exception {
        save(student("p-2", "pepito.perez@konradlorenz.edu.co", "Pepito", "Perez"));

        mockMvc.perform(post("/internal/users")
                        .header(InternalTokenInterceptor.HEADER, INTERNAL_TOKEN)
                        .contentType(MediaType.APPLICATION_JSON).content("""
                                {"email": "pepito.perez@konradlorenz.edu.co", "firstName": "Pepito",
                                 "lastName": "Perez", "roles": ["ROLE_PROFESSOR"]}"""))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.roles[0]").value("ROLE_PROFESSOR"));

        assertThat(outbox()).isEmpty();
    }
}
