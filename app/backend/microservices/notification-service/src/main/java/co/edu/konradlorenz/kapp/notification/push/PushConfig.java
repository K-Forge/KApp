package co.edu.konradlorenz.kapp.notification.push;

import org.springframework.boot.autoconfigure.condition.ConditionalOnMissingBean;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

@Configuration
public class PushConfig {

    /** A real adapter, when there is one, replaces this by being a {@link PushSender} bean. */
    @Bean
    @ConditionalOnMissingBean(PushSender.class)
    PushSender noopPushSender() {
        return new NoopPushSender();
    }
}
