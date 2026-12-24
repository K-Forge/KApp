package co.edu.konradlorenz.kapp.user.catalog;

import feign.FeignException;
import feign.Request;
import feign.RequestTemplate;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.web.context.request.RequestContextHolder;
import org.springframework.web.context.request.ServletRequestAttributes;

import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.HashMap;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/** {@link ProgramNames} and its client's configuration, without a server or a database (#143). */
class ProgramNamesTest {

    private final ProgramCatalogClient catalog = mock(ProgramCatalogClient.class);
    private final MutableClock clock = new MutableClock(Instant.parse("2026-12-18T15:00:00Z"));
    private final ProgramNames names = new ProgramNames(catalog, clock);

    @Test
    @DisplayName("Spring builds it from the catalog client alone, so the service's context loads")
    void spring_buildsItThroughThePublicConstructor() {
        try (var context = new org.springframework.context.annotation.AnnotationConfigApplicationContext()) {
            context.registerBean(ProgramCatalogClient.class, () -> catalog);
            context.register(ProgramNames.class);
            context.refresh();
            assertThat(context.getBean(ProgramNames.class)).isNotNull();
        }
    }

    @AfterEach
    void noRequest() {
        RequestContextHolder.resetRequestAttributes();
    }

    @Test
    @DisplayName("the catalog's name, asked once an hour")
    void catalogName_isKeptAnHour() {
        when(catalog.program("506")).thenReturn(new ProgramCatalogClient.CatalogProgram("506", "Ingeniería de Sistemas"));

        assertThat(names.nameOf("506")).contains("Ingeniería de Sistemas");
        assertThat(names.nameOf("506")).contains("Ingeniería de Sistemas");
        verify(catalog, times(1)).program("506");

        clock.now = clock.now.plus(ProgramNames.KEPT_FOR).plusSeconds(1);
        names.nameOf("506");
        verify(catalog, times(2)).program("506");
    }

    @Test
    @DisplayName("a program the catalog does not know has no name, and is not asked again within the hour")
    void unknownProgram_isEmpty() {
        when(catalog.program("999")).thenThrow(notFound());

        assertThat(names.nameOf("999")).isEmpty();
        assertThat(names.nameOf("999")).isEmpty();
        verify(catalog, times(1)).program("999");
    }

    @Test
    @DisplayName("an unreachable catalog has no name this time, and is asked again next time")
    void unreachableCatalog_isAskedAgain() {
        when(catalog.program("506")).thenThrow(new RuntimeException("Connection refused"))
                .thenReturn(new ProgramCatalogClient.CatalogProgram("506", "Ingeniería de Sistemas"));

        assertThat(names.nameOf("506")).isEmpty();
        assertThat(names.nameOf("506")).contains("Ingeniería de Sistemas");
    }

    @Test
    @DisplayName("no code, no question")
    void noCode_isEmpty() {
        assertThat(names.nameOf(null)).isEmpty();
        assertThat(names.nameOf(" ")).isEmpty();
    }

    @Test
    @DisplayName("the catalog is asked with the student's own token, and with none when there is no request")
    void forwardsTheCallersToken() {
        var interceptor = new ProgramCatalogClientConfig().forwardTheCallersToken();

        RequestTemplate outside = new RequestTemplate();
        interceptor.apply(outside);
        assertThat(outside.headers()).doesNotContainKey("Authorization");

        MockHttpServletRequest request = new MockHttpServletRequest();
        request.addHeader("Authorization", "Bearer the-students-token");
        RequestContextHolder.setRequestAttributes(new ServletRequestAttributes(request));
        RequestTemplate inside = new RequestTemplate();
        interceptor.apply(inside);
        assertThat(inside.headers().get("Authorization")).containsExactly("Bearer the-students-token");
    }

    private static FeignException notFound() {
        Request request = Request.create(Request.HttpMethod.GET, "/api/catalog/programs/999", new HashMap<>(),
                null, StandardCharsets.UTF_8, new RequestTemplate());
        return new FeignException.NotFound("404", request, null, null);
    }

    private static final class MutableClock extends Clock {
        Instant now;

        MutableClock(Instant now) {
            this.now = now;
        }

        @Override
        public ZoneOffset getZone() {
            return ZoneOffset.UTC;
        }

        @Override
        public Clock withZone(java.time.ZoneId zone) {
            return this;
        }

        @Override
        public Instant instant() {
            return now;
        }
    }
}
