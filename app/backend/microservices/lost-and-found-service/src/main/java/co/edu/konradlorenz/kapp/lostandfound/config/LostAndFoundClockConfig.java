package co.edu.konradlorenz.kapp.lostandfound.config;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

import java.time.Clock;

/** UTC: every expiry and timestamp is the same on every machine, and a test can replace the clock. */
@Configuration
public class LostAndFoundClockConfig {

    @Bean
    public Clock lostAndFoundClock() {
        return Clock.systemUTC();
    }
}
