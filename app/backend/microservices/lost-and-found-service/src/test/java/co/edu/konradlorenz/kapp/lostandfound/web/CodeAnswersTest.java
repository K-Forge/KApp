package co.edu.konradlorenz.kapp.lostandfound.web;

import co.edu.konradlorenz.kapp.lostandfound.AbstractLostAndFoundTest;
import co.edu.konradlorenz.kapp.lostandfound.domain.CodeKind;
import co.edu.konradlorenz.kapp.lostandfound.service.CodeGate;
import org.bson.Document;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.annotation.Import;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import co.edu.konradlorenz.kapp.common.security.CurrentUser;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.matchesPattern;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** What a client sees when a code is wrong or an account is locked, through a probe that does nothing else. */
@Import(CodeAnswersTest.Probe.class)
class CodeAnswersTest extends AbstractLostAndFoundTest {

    @RestController
    static class Probe {
        @Autowired
        CodeGate gate;

        @PostMapping("/api/lost-and-found/probe")
        String redeem(@RequestParam String code) {
            return gate.redeem(CodeKind.HAND_IN, code, CurrentUser.id(), spent -> "ok");
        }
    }

    @BeforeEach
    void clean() {
        mongoTemplate.getCollection("codes").deleteMany(new Document());
        mongoTemplate.getCollection("codeAttempts").deleteMany(new Document());
    }

    @Test
    void aWrongCodeIs403WithTheContractsBody() throws Exception {
        mockMvc.perform(post("/api/lost-and-found/probe").param("code", "ZZZZZZZZ").with(student(ANA)))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.status").value(403))
                .andExpect(jsonPath("$.message").value("El código no es válido."))
                .andExpect(jsonPath("$.path").value("/api/lost-and-found/probe"));
    }

    @Test
    void theSixthWrongCodeIs429WithRetryAfter() throws Exception {
        for (int i = 0; i < 5; i++) {
            mockMvc.perform(post("/api/lost-and-found/probe").param("code", "ZZZZZZZZ").with(student(ANA)))
                    .andExpect(status().isForbidden());
        }
        String code = codes();
        mockMvc.perform(post("/api/lost-and-found/probe").param("code", code).with(student(ANA)))
                .andExpect(status().isTooManyRequests())
                .andExpect(header().string("Retry-After", matchesPattern("\\d+")))
                .andExpect(jsonPath("$.status").value(429));
        assertThat(mongoTemplate.getCollection("codes").find(new Document("usedAt", null)).first()).isNotNull();
    }

    @Autowired
    co.edu.konradlorenz.kapp.lostandfound.service.CodeService codeService;

    private String codes() {
        return codeService.issue(CodeKind.HAND_IN, null, DESK).code();
    }
}
