package co.edu.konradlorenz.kapp.report.config;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

import java.time.Clock;

/** UTC: every timestamp and every limit window is the same on every machine, and a test can replace the clock. */
@Configuration
public class ReportClockConfig {

    @Bean
    public Clock reportClock() {
        return Clock.systemUTC();
    }
}
