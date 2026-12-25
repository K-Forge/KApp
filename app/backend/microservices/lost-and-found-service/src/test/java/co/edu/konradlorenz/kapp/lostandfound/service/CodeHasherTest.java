package co.edu.konradlorenz.kapp.lostandfound.service;

import co.edu.konradlorenz.kapp.lostandfound.config.CodeSecretGuard.CodeSecret;
import co.edu.konradlorenz.kapp.lostandfound.domain.CodeKind;
import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

class CodeHasherTest {

    private static final CodeSecret ONE = new CodeSecret("one-".repeat(10));
    private static final CodeSecret TWO = new CodeSecret("two-".repeat(10));

    @Test
    void theSameCodeHashesTheSameAndNeverToItself() {
        var hasher = new CodeHasher(ONE);
        String hash = hasher.hash(CodeKind.HAND_IN, "K7QM2XRP");
        assertThat(hash).isEqualTo(hasher.hash(CodeKind.HAND_IN, "K7QM2XRP")).doesNotContain("K7QM2XRP").hasSize(64);
    }

    @Test
    void aPersonTypingItInLowerCaseWithSpacesMeansTheSameCode() {
        var hasher = new CodeHasher(ONE);
        assertThat(hasher.hash(CodeKind.HAND_IN, "  k7qm2xrp ")).isEqualTo(hasher.hash(CodeKind.HAND_IN, "K7QM2XRP"));
    }

    @Test
    void theKindAndTheSecretChangeTheHash() {
        assertThat(new CodeHasher(ONE).hash(CodeKind.HAND_IN, "K7QM2XRP"))
                .isNotEqualTo(new CodeHasher(ONE).hash(CodeKind.DELIVERY, "K7QM2XRP"))
                .isNotEqualTo(new CodeHasher(TWO).hash(CodeKind.HAND_IN, "K7QM2XRP"));
    }
}
