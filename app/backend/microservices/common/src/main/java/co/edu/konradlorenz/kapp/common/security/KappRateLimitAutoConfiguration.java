package co.edu.konradlorenz.kapp.common.security;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.AutoConfiguration;
import org.springframework.boot.autoconfigure.condition.ConditionalOnClass;
import org.springframework.boot.autoconfigure.condition.ConditionalOnExpression;
import org.springframework.boot.autoconfigure.condition.ConditionalOnWebApplication;
import org.springframework.boot.autoconfigure.security.SecurityProperties;
import org.springframework.boot.web.servlet.FilterRegistrationBean;
import org.springframework.context.annotation.Bean;
import org.springframework.security.oauth2.server.resource.authentication.JwtAuthenticationToken;

import java.time.Clock;

/**
 * Puts {@link AccountRateLimitFilter} behind Spring Security in every servlet service.
 *
 * <p>{@code kapp.rate-limit.per-account} (or {@code KAPP_RATE_LIMIT_PER_ACCOUNT}) is the requests an account may make
 * to one service in a minute, 600 unless said otherwise, which is far above what an app or the portal asks. Zero or
 * less turns the limit off.
 */
@AutoConfiguration
@ConditionalOnClass(JwtAuthenticationToken.class)
@ConditionalOnWebApplication(type = ConditionalOnWebApplication.Type.SERVLET)
@ConditionalOnExpression("${kapp.rate-limit.per-account:600} > 0")
public class KappRateLimitAutoConfiguration {

    @Bean
    FilterRegistrationBean<AccountRateLimitFilter> kappAccountRateLimit(
            @Value("${kapp.rate-limit.per-account:600}") int perMinute, ObjectMapper mapper) {
        var registration = new FilterRegistrationBean<>(
                new AccountRateLimitFilter(perMinute, Clock.systemUTC(), mapper));
        // After the security chain, which is what puts the verified caller in the context.
        registration.setOrder(SecurityProperties.DEFAULT_FILTER_ORDER + 10);
        return registration;
    }
}
