package co.edu.konradlorenz.kapp.common.security;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.datatype.jsr310.JavaTimeModule;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockFilterChain;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.security.oauth2.server.resource.authentication.JwtAuthenticationToken;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneId;
import java.time.ZoneOffset;

import static org.assertj.core.api.Assertions.assertThat;

class AccountRateLimitFilterTest {

    private Instant now = Instant.parse("2027-01-01T12:00:00Z");

    private final Clock clock = new Clock() {
        @Override
        public ZoneId getZone() {
            return ZoneOffset.UTC;
        }

        @Override
        public Clock withZone(ZoneId zone) {
            return this;
        }

        @Override
        public Instant instant() {
            return now;
        }
    };

    private final AccountRateLimitFilter filter =
            new AccountRateLimitFilter(3, clock, new ObjectMapper().registerModule(new JavaTimeModule()));

    @AfterEach
    void forget() {
        SecurityContextHolder.clearContext();
    }

    private MockHttpServletResponse ask(String account) throws Exception {
        if (account == null) {
            SecurityContextHolder.clearContext();
        } else {
            Jwt jwt = Jwt.withTokenValue("t").header("alg", "RS256").subject(account).build();
            SecurityContextHolder.getContext().setAuthentication(new JwtAuthenticationToken(jwt));
        }
        var response = new MockHttpServletResponse();
        filter.doFilter(new MockHttpServletRequest("GET", "/api/x"), response, new MockFilterChain());
        return response;
    }

    @Test
    @DisplayName("an account over its minute is told to wait, and another is not affected")
    void oneAccountAtATime() throws Exception {
        for (int i = 0; i < 3; i++) {
            assertThat(ask("ana").getStatus()).isEqualTo(200);
        }
        now = now.plus(Duration.ofSeconds(20));

        MockHttpServletResponse refused = ask("ana");

        assertThat(refused.getStatus()).isEqualTo(429);
        assertThat(refused.getHeader("Retry-After")).isEqualTo("40");
        assertThat(refused.getContentAsString()).contains("\"status\":429").doesNotContain("ana");
        assertThat(ask("luis").getStatus()).isEqualTo(200);
    }

    @Test
    @DisplayName("the next minute starts again, and ended windows are forgotten")
    void theWindowEnds() throws Exception {
        for (int i = 0; i < 4; i++) {
            ask("ana");
        }
        now = now.plus(Duration.ofMinutes(1));

        assertThat(ask("luis").getStatus()).isEqualTo(200);
        assertThat(filter.counted()).isEqualTo(1);
        assertThat(ask("ana").getStatus()).isEqualTo(200);
    }

    @Test
    @DisplayName("a request with no verified token is not counted")
    void anonymousIsNotCounted() throws Exception {
        for (int i = 0; i < 10; i++) {
            assertThat(ask(null).getStatus()).isEqualTo(200);
        }
        assertThat(filter.counted()).isZero();
    }
}
