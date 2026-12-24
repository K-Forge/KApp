package co.edu.konradlorenz.kapp.user.notice;

import co.edu.konradlorenz.kapp.common.feign.InternalTokenInterceptor;
import co.edu.konradlorenz.kapp.user.AbstractUserServiceTest;
import org.junit.jupiter.api.BeforeEach;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.http.MediaType;

import java.util.List;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** Shared by the outbox suites: an empty outbox and the call auth-service makes to change roles. */
abstract class AbstractOutboxTest extends AbstractUserServiceTest {

    @BeforeEach
    void clearOutbox() {
        mongoTemplate.remove(new Query(), OutboxMessage.class);
    }

    protected void changeRoles(String userId, String... roles) throws Exception {
        String list = String.join("\", \"", roles);
        mockMvc.perform(put("/internal/users/{id}/roles", userId)
                        .header(InternalTokenInterceptor.HEADER, INTERNAL_TOKEN)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"roles\": [\"" + list + "\"]}"))
                .andExpect(status().isOk());
    }

    protected List<OutboxMessage> outbox() {
        return mongoTemplate.findAll(OutboxMessage.class);
    }

    protected OutboxMessage outboxOf(String type) {
        return mongoTemplate.findOne(new Query(Criteria.where("type").is(type)), OutboxMessage.class);
    }
}
