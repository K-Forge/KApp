package co.edu.konradlorenz.kapp.gateway.config;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.web.server.adapter.ForwardedHeaderTransformer;

import java.util.List;

/**
 * Believes {@code X-Forwarded-*} only from the proxies named in {@code kapp.trusted-proxies}. From anyone else
 * the headers are dropped, so a caller cannot choose the address the rate limit counts it by. Loopback by
 * default, where only a process on the same machine writes from.
 *
 * <p>The bean's name is what {@code WebHttpHandlerBuilder} looks for. It replaces the one
 * {@code server.forward-headers-strategy: framework} would register, which believes every caller.
 */
@Configuration
public class ForwardedHeadersConfig {

    @Bean
    ForwardedHeaderTransformer forwardedHeaderTransformer(
            @Value("${kapp.trusted-proxies:127.0.0.1,::1}") List<String> trustedProxies) {
        return new TrustedProxyHeaderTransformer(trustedProxies);
    }
}
