package co.edu.konradlorenz.kapp.report.service;

import co.edu.konradlorenz.kapp.report.domain.ReportStatus;
import co.edu.konradlorenz.kapp.report.domain.StoredReport;
import co.edu.konradlorenz.kapp.report.web.dto.ReportDto;
import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.EnumSet;
import java.util.Set;

import static org.assertj.core.api.Assertions.assertThat;

/** The rule of the text, state by state: nobody but its author reads it before maintenance validates the report. */
class ReportViewsTest {

    private static final String AUTHOR = "author-1";
    private static final String OTHER = "someone-else";
    private static final Set<ReportStatus> AFTER_VALIDATION =
            EnumSet.of(ReportStatus.VALIDATED, ReportStatus.IN_PROGRESS, ReportStatus.RESOLVED);

    private static StoredReport in(ReportStatus status) {
        Instant now = Instant.now();
        return new StoredReport("r-1", "LIGHTING", "texto que nombra a alguien", "EC", "Edificio Central", "P2",
                "Piso 2", null, null, "2026-12-25", status, AUTHOR, "autor@konradlorenz.edu.co", now, now, 3, null);
    }

    @Test
    void aThirdPartyReadsTheTextOnlyOnceTheReportWasValidated() {
        for (ReportStatus status : ReportStatus.values()) {
            ReportDto seen = ReportViews.forMember(in(status), OTHER, false, "motivo");
            if (AFTER_VALIDATION.contains(status)) {
                assertThat(seen.description()).as(status.name()).isEqualTo("texto que nombra a alguien");
            } else {
                assertThat(seen.description()).as(status.name() + " stays hidden").isNull();
            }
            assertThat(seen.dismissalReason()).as(status.name() + ": the reason is the author's").isNull();
            assertThat(seen.mine()).isFalse();
        }
    }

    @Test
    void theAuthorReadsTheirTextAndTheReasonInEveryState() {
        for (ReportStatus status : ReportStatus.values()) {
            ReportDto seen = ReportViews.forMember(in(status), AUTHOR, false, "motivo");
            assertThat(seen.description()).as(status.name()).isEqualTo("texto que nombra a alguien");
            assertThat(seen.dismissalReason()).as(status.name()).isEqualTo("motivo");
            assertThat(seen.mine()).isTrue();
            assertThat(seen.affectedByMe()).isTrue();
        }
    }

    @Test
    void theTextIsHiddenForEveryStateThatIsNotListedAsPublic() {
        assertThat(ReportViews.TEXT_PUBLIC)
                .containsExactlyInAnyOrder(ReportStatus.VALIDATED, ReportStatus.IN_PROGRESS, ReportStatus.RESOLVED);
    }
}
