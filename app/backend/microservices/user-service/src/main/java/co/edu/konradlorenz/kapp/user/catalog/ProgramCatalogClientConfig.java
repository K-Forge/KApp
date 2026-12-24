package co.edu.konradlorenz.kapp.user.catalog;

import feign.Request;
import feign.RequestInterceptor;
import feign.Retryer;
import org.springframework.context.annotation.Bean;
import org.springframework.http.HttpHeaders;
import org.springframework.web.context.request.RequestContextHolder;
import org.springframework.web.context.request.ServletRequestAttributes;

import java.util.concurrent.TimeUnit;

/**
 * Per-client configuration for {@link ProgramCatalogClient}. Not {@code @Configuration}, so it
 * applies to that client only: the student's bearer token reaches the catalog and nothing else.
 *
 * <p>Short timeouts and no retries: a profile is waiting on it, and without the catalog the profile
 * still shows SINU's own spelling of the program.
 */
public class ProgramCatalogClientConfig {

    @Bean
    public RequestInterceptor forwardTheCallersToken() {
        return template -> {
            if (RequestContextHolder.getRequestAttributes() instanceof ServletRequestAttributes request) {
                String authorization = request.getRequest().getHeader(HttpHeaders.AUTHORIZATION);
                if (authorization != null) {
                    template.header(HttpHeaders.AUTHORIZATION, authorization);
                }
            }
        };
    }

    @Bean
    public Retryer retryer() {
        return Retryer.NEVER_RETRY;
    }

    @Bean
    public Request.Options options() {
        return new Request.Options(2, TimeUnit.SECONDS, 3, TimeUnit.SECONDS, true);
    }
}
