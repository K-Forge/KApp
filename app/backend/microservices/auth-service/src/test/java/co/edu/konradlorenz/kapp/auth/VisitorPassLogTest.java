package co.edu.konradlorenz.kapp.auth;

import co.edu.konradlorenz.kapp.auth.domain.VisitorPass;
import co.edu.konradlorenz.kapp.auth.domain.VisitorPassRepository;
import co.edu.konradlorenz.kapp.auth.jwt.JwtIssuer;
import co.edu.konradlorenz.kapp.auth.service.VisitorPassService;
import co.edu.konradlorenz.kapp.common.error.GlobalExceptionHandler;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.web.servlet.HandlerMapping;

import java.time.Instant;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

/** A visitor pass's code opens the map: it is not written to the log, whole. */
@ExtendWith(OutputCaptureExtension.class)
class VisitorPassLogTest {

    private static final String CODE = "MARK-CODE-7Q";

    @Test
    @DisplayName("revoking a pass writes only its last two characters")
    void revokingWritesNoCode(CapturedOutput output) {
        VisitorPassRepository passes = mock(VisitorPassRepository.class);
        VisitorPass pass = new VisitorPass("1", CODE, "reception", null, Instant.now(), Instant.now().plusSeconds(60),
                null, null, null, null, null, Instant.now().plusSeconds(60));
        when(passes.findByCode(CODE)).thenReturn(Optional.of(pass));

        new VisitorPassService(passes, mock(MongoTemplate.class), mock(JwtIssuer.class)).revoke(CODE);

        assertThat(output.getAll()).contains("ending in 7Q").doesNotContain("MARK-CODE");
    }

    @Test
    @DisplayName("a fault while redeeming writes the route's template, not the address with the code")
    void aFaultWritesTheTemplate(CapturedOutput output) {
        MockHttpServletRequest request = new MockHttpServletRequest("POST", "/auth/visitor-passes/" + CODE + "/redeem");
        request.setQueryString("code=" + CODE);
        request.setAttribute(HandlerMapping.BEST_MATCHING_PATTERN_ATTRIBUTE, "/auth/visitor-passes/{code}/redeem");

        new GlobalExceptionHandler().handleUnexpected(new IllegalStateException("a fault"), request);

        assertThat(output.getAll()).contains("/auth/visitor-passes/{code}/redeem").doesNotContain("MARK-CODE");
    }
}
