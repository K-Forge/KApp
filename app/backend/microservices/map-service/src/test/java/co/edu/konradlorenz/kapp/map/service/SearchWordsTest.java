package co.edu.konradlorenz.kapp.map.service;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

class SearchWordsTest {

    @Test
    @DisplayName("words are lower case, without accents, and the door code is also written together")
    void cutsASpaceIntoWords() {
        assertThat(SearchWords.ofSpace("503-S", "Salón de Matemáticas", List.of("Baño")))
                .containsExactly("503", "s", "503s", "salon", "de", "matematicas", "bano");
        assertThat(SearchWords.ofSpace(null, "Gimnasio", null)).containsExactly("gimnasio");
    }

    @Test
    @DisplayName("nothing typed reaches the expression but letters and digits")
    void aQueryIsOnlyWords() {
        assertThat(SearchWords.ofQuery("  .* ( [a-z]+ | ^$ \\E ")).containsExactly("a", "z", "e");
        assertThat(SearchWords.ofQuery(".* ()")).isEmpty();
    }

    @Test
    @DisplayName("articles are left out unless they are all there is, and eight words are the most")
    void limitsTheQuery() {
        assertThat(SearchWords.ofQuery("sala de sistemas")).containsExactly("sala", "sistemas");
        assertThat(SearchWords.ofQuery("el")).containsExactly("el");
        assertThat(SearchWords.ofQuery("a1 a2 a3 a4 a5 a6 a7 a8 a9 a10")).hasSize(SearchWords.MAX_QUERY_WORDS);
    }

    @Test
    @DisplayName("a plural also looks for its singular")
    void readsPlurals() {
        assertThat(SearchWords.variants("salones")).contains("salon");
        assertThat(SearchWords.variants("sistemas")).contains("sistema");
        assertThat(SearchWords.variants("tres")).containsExactly("tres", "tre");
    }
}
