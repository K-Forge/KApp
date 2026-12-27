package co.edu.konradlorenz.kapp.map.service;

import co.edu.konradlorenz.kapp.map.domain.SpaceDocument;
import org.springframework.data.domain.Sort;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.stereotype.Component;
import org.springframework.util.StringUtils;

import java.util.Comparator;
import java.util.List;

/**
 * The campus-wide space search, which answers while a name is still being typed.
 *
 * <p>Every space stores its {@link SearchWords}: lower case and without accents, so both
 * insensitivities are settled when the space is written. A typed word matches a stored word that
 * starts with it, through an anchored, case-sensitive regular expression, which MongoDB answers
 * from the index on the words. The word holds letters and digits only, so it cannot carry an
 * expression of its own.
 *
 * <h2>Two rules</h2>
 * The spaces that hold every word; only when the filters leave none, the spaces that hold at least
 * one, not counting single letters. "sala de sistemas" still finds "Laboratorio de Sistemas", and
 * "salón 405" finds a room that is not called "salón". The rule is chosen over the whole answer, never page by page.
 *
 * <h2>Ranking</h2>
 * More words matched first; then the space whose door code is one of the words; then more whole
 * words; then building, floor level and {@code code}, so that equal ranks never show one space on
 * two pages. Ranked here rather than in the database: a campus is some hundreds of spaces.
 */
@Component
public class SpaceSearch {

    private final MongoTemplate mongo;

    public SpaceSearch(MongoTemplate mongo) {
        this.mongo = mongo;
    }

    /**
     * @param content       the requested page, most relevant first
     * @param totalElements matches across every page
     */
    public record Result(List<SpaceDocument> content, long totalElements) {
    }

    /**
     * @param typeCodes null for any type; otherwise the space's type has to be one of these. A
     *                  category filter arrives here already resolved to its types
     * @param wing      a wing code of the building
     * @param floorCode a floor code, meaningful together with a building
     */
    public record Filters(String q, String campus, List<String> typeCodes, String buildingCode,
                          String wing, String floorCode) {
    }

    public Result search(Filters filters, int page, int size) {
        if (!StringUtils.hasText(filters.q())) {
            // No term at all is a different question: "show me what is in this building",
            // which is how somebody manages a floor rather than how a student finds a room.
            return browse(filters, page, size);
        }
        List<String> words = SearchWords.ofQuery(filters.q());
        if (words.isEmpty()) {
            // Punctuation only: nothing to look for.
            return new Result(List.of(), 0);
        }
        List<SpaceDocument> found = mongo.find(buildFilter(words, true, filters), SpaceDocument.class);
        // A lone letter begins too many words to find anything by itself.
        List<String> telling = words.stream().filter(word -> word.length() > 1).toList();
        if (found.isEmpty() && words.size() > 1 && !telling.isEmpty()) {
            found = mongo.find(buildFilter(telling, false, filters), SpaceDocument.class);
        }
        List<SpaceDocument> content = found.stream()
                .map(space -> Ranked.of(space, words))
                .sorted(Ranked.ORDER)
                .map(Ranked::space)
                .skip((long) page * size)
                .limit(size)
                .toList();
        return new Result(content, found.size());
    }

    /**
     * Listing rather than searching: every space matching the filters, in reading order.
     *
     * <p>Unbounded in principle and bounded in practice by the same page size the search uses.
     * No word is involved: "everything in building A" has nothing to match on.
     */
    private Result browse(Filters filters, int page, int size) {
        Query query = new Query();
        addFilters(query, filters);

        long total = mongo.count(query, SpaceDocument.class);

        query.with(Sort.by(Sort.Direction.ASC, "buildingCode", "floorLevel", "code"));
        query.skip((long) page * size).limit(size);

        return new Result(mongo.find(query, SpaceDocument.class), total);
    }

    /**
     * The one place the search filter is assembled, shared by {@link #search} and by
     * {@code SpaceSearchIndexTest}, which hands this exact filter to MongoDB's
     * {@code explain} to prove it is served from the index on the words.
     *
     * @param words as {@link SearchWords#ofQuery} cut them; never the raw {@code q}
     * @param every whether a space has to hold every word, or one is enough
     */
    static Query buildFilter(List<String> words, boolean every, Filters filters) {
        List<Criteria> each = words.stream()
                .map(word -> new Criteria().orOperator(SearchWords.variants(word).stream()
                        .map(variant -> Criteria.where(SearchWords.FIELD).regex("^" + variant))
                        .toList()))
                .toList();
        Query query = new Query(every ? new Criteria().andOperator(each) : new Criteria().orOperator(each));
        addFilters(query, filters);
        return query;
    }

    private static void addFilters(Query query, Filters filters) {
        if (StringUtils.hasText(filters.campus())) {
            query.addCriteria(Criteria.where("campus").is(filters.campus()));
        }
        if (filters.typeCodes() != null) {
            query.addCriteria(Criteria.where("typeCode").in(filters.typeCodes()));
        }
        if (StringUtils.hasText(filters.buildingCode())) {
            query.addCriteria(Criteria.where("buildingCode").is(filters.buildingCode()));
        }
        if (StringUtils.hasText(filters.wing())) {
            // The wing is a stored field, not a suffix parsed out of the code at query time:
            // Bienestar's rooms carry no wing mark at all.
            query.addCriteria(Criteria.where("wing").is(filters.wing()));
        }
        if (StringUtils.hasText(filters.floorCode())) {
            query.addCriteria(Criteria.where("floorCode").is(filters.floorCode()));
        }
    }

    private record Ranked(SpaceDocument space, long matched, boolean door, long whole) {

        static final Comparator<Ranked> ORDER = Comparator
                .comparingLong(Ranked::matched).reversed()
                .thenComparing(Ranked::door, Comparator.reverseOrder())
                .thenComparing(Ranked::whole, Comparator.reverseOrder())
                .thenComparing(ranked -> ranked.space().buildingCode())
                .thenComparingDouble(ranked -> ranked.space().floorLevel())
                .thenComparing(ranked -> ranked.space().code());

        static Ranked of(SpaceDocument space, List<String> words) {
            List<String> stored = SearchWords.ofSpace(space.doorCode(), space.name(), space.aliases());
            String door = String.join("", SearchWords.split(space.doorCode()));
            long matched = words.stream()
                    .filter(word -> SearchWords.variants(word).stream()
                            .anyMatch(variant -> stored.stream().anyMatch(s -> s.startsWith(variant))))
                    .count();
            long whole = words.stream()
                    .filter(word -> SearchWords.variants(word).stream().anyMatch(stored::contains))
                    .count();
            boolean exactDoor = !door.isEmpty() && (words.contains(door) || door.equals(String.join("", words)));
            return new Ranked(space, matched, exactDoor, whole);
        }
    }
}
