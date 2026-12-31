package co.edu.konradlorenz.kapp.map.service;

import java.text.Normalizer;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;

/**
 * The words the space search matches on: lower case, without accents, letters and digits only.
 * A stored space and a typed query are cut the same way, so a word of one can only be compared with
 * a word of the other, and nothing typed can reach MongoDB as part of a regular expression.
 */
public final class SearchWords {

    /** The stored field, multikey-indexed. Internal: no answer and no export carries it. */
    public static final String FIELD = "searchWords";

    static final int MAX_QUERY_WORDS = 8;
    private static final int MAX_WORD_LENGTH = 64;
    private static final Set<String> STOP_WORDS = Set.of("de", "la", "el", "los", "las", "del", "y", "en");

    private SearchWords() {
    }

    /**
     * @return the words of a space: of its door code, its name and its aliases, and the door code
     *         written together ({@code 503s} for {@code 503-S}). Never its internal code
     */
    public static List<String> ofSpace(String doorCode, String name, List<String> aliases) {
        Set<String> words = new LinkedHashSet<>(split(doorCode));
        words.add(String.join("", split(doorCode)));
        words.addAll(split(name));
        if (aliases != null) {
            aliases.forEach(alias -> words.addAll(split(alias)));
        }
        words.remove("");
        return List.copyOf(words);
    }

    /**
     * @return the words to look for, at most {@value #MAX_QUERY_WORDS}. Articles and prepositions are
     *         left out unless they are all there is: "el" may be the start of "electrónica"
     */
    static List<String> ofQuery(String q) {
        List<String> words = split(q).stream().distinct().toList();
        List<String> meaningful = words.stream().filter(word -> !STOP_WORDS.contains(word)).toList();
        return (meaningful.isEmpty() ? words : meaningful).stream().limit(MAX_QUERY_WORDS).toList();
    }

    /** @return the word and, when it reads as a plural, its singular: "salones" also finds "salon" */
    static List<String> variants(String word) {
        List<String> variants = new ArrayList<>(List.of(word));
        if (word.length() > 4 && word.endsWith("es")) {
            variants.add(word.substring(0, word.length() - 2));
        }
        if (word.length() > 3 && word.endsWith("s")) {
            variants.add(word.substring(0, word.length() - 1));
        }
        return variants;
    }

    static List<String> split(String text) {
        if (text == null) {
            return List.of();
        }
        String plain = Normalizer.normalize(text, Normalizer.Form.NFD)
                .replaceAll("\\p{M}", "")
                .toLowerCase(Locale.ROOT);
        return Arrays.stream(plain.split("[^\\p{L}\\p{Nd}]+"))
                .filter(word -> !word.isEmpty())
                .map(word -> word.substring(0, Math.min(word.length(), MAX_WORD_LENGTH)))
                .toList();
    }
}
