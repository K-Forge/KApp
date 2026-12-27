package co.edu.konradlorenz.kapp.map.service;

import co.edu.konradlorenz.kapp.map.domain.SpaceDocument;
import org.bson.Document;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.query.Criteria;
import org.springframework.data.mongodb.core.query.Query;
import org.springframework.test.context.TestPropertySource;
import org.testcontainers.containers.MongoDBContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Proves, rather than asserts, that {@link SpaceSearch} is served from
 * {@code ix_spaces_search_words} rather than a collection scan - modelled on
 * {@code user-service}'s {@code DirectorySearchIndexTest}.
 *
 * <p>An {@code IXSCAN} alone does not mean a query is cheap: an unanchored or case-insensitive
 * regular expression walks the whole index. So the plan is checked and so is
 * {@code totalDocsExamined}, which has to follow what is returned, not the size of the collection.
 */
@SpringBootTest
@Testcontainers
@TestPropertySource(properties = {
        // The placeholder campus is these tests' fixture; SurveyedCampusTest covers the survey.
        "kapp.map.survey-seed=false"
})
class SpaceSearchIndexTest {

    @Container
    @ServiceConnection
    static final MongoDBContainer MONGO = new MongoDBContainer("mongo:7.0");

    private static final int FILLER_SPACES = 50;

    @Autowired
    private MongoTemplate mongoTemplate;

    @Autowired
    private SpaceSearch spaceSearch;

    /**
     * One real, uniquely-matching room plus enough filler that "examined 1 document" and
     * "examined the whole collection" are unmistakably different numbers. The placeholder
     * seed migration also runs in this context, so the true collection size is larger still
     * - the assertions only ever require "small", never an exact total.
     */
    @BeforeEach
    void seedFillerSpaces() {
        Instant now = Instant.now();
        // The (buildingId, code) pair is uniquely indexed, and @BeforeEach reruns for every
        // test method against the SAME Mongo container - so buildingId is randomised per
        // call rather than a fixed "filler-building", or the second test method in this
        // class would fail on a duplicate key rather than on anything it is actually
        // testing.
        String fillerBuildingId = UUID.randomUUID().toString();
        for (int i = 1; i <= FILLER_SPACES; i++) {
            mongoTemplate.save(new SpaceDocument(
                UUID.randomUUID().toString(),
                "FILL" + i,
                "FILL" + i,
                "FILL" + i,
                null,
                "Filler space " + i,
                "OTHER",
                fillerBuildingId,
                "FILL",
                "Sede Test",
                "P1",
                1,
                List.of(),
                null,
                List.of(),
                null,
                null,
                null,
                null,
                false,
                now,
                now));
        }
    }

    @Test
    @DisplayName("the filter SpaceSearch builds is answered by the index on the words, not a collection scan")
    void searchAvoidsACollectionScan() {
        Query filter = SpaceSearch.buildFilter(List.of("302"), true, new SpaceSearch.Filters("302", null, null, null, null, null));

        Document plan = winningPlanOf(explain(filter));

        assertThat(plan.toJson())
                .contains("ix_spaces_search_words")
                .doesNotContain("COLLSCAN");
    }

    @Test
    @DisplayName("the index scan examines only the matching document, not the filler collection")
    void searchExaminesOnlyMatchingDocuments() {
        Query filter = SpaceSearch.buildFilter(List.of("302"), true, new SpaceSearch.Filters("302", null, null, null, null, null));

        Document stats = executionStatsOf(explain(filter));

        // One document holds a word starting with "302". Anything approaching the filler count
        // would mean the scan degenerated into reading everything.
        assertThat(stats.getInteger("nReturned")).isEqualTo(1);
        assertThat(stats.getInteger("totalDocsExamined")).isEqualTo(1);
        assertThat(stats.getInteger("totalDocsExamined"))
                .as("examined should track returned, not the filler collection size")
                .isEqualTo(stats.getInteger("nReturned"));
    }

    @Test
    @DisplayName("the rule that accepts one word of several is answered by the index too")
    void pagedQueryStillUsesTheIndex() {
        Query filter = SpaceSearch.buildFilter(List.of("302", "nothing"), false,
                new SpaceSearch.Filters("302 nothing", null, null, null, null, null));
        Document explained = explain(filter);
        Document plan = winningPlanOf(explained);
        Document stats = executionStatsOf(explained);

        assertThat(plan.toJson()).contains("ix_spaces_search_words").doesNotContain("COLLSCAN");
        assertThat(stats.getInteger("totalDocsExamined")).isEqualTo(1);
    }

    @Test
    @DisplayName("extra filter criteria (campus/type/buildingCode) still resolve through the same index")
    void combinedCriteriaStillUsesTheIndex() {
        Query filter = SpaceSearch.buildFilter(List.of("302"), true,
                new SpaceSearch.Filters("302", "Sede Principal", List.of("LAB"), "A", null, null));

        Document plan = winningPlanOf(explain(filter));

        assertThat(plan.toJson()).contains("ix_spaces_search_words").doesNotContain("COLLSCAN");
    }

    @Test
    @DisplayName("control: a naive case-insensitive regex on the same fields examines the whole collection")
    void theNaiveRegexAlternativeWouldScanEverything() {
        // The implementation SpaceSearch deliberately does not use - see its class javadoc.
        // Unanchored because "sistemas" can be anywhere in the alias, which is exactly the
        // shape a hand-rolled "search" tends to take.
        Query naive = new Query(Criteria.where("name").regex("sistemas", "i"));

        Document explained = explain(naive);
        Document plan = winningPlanOf(explained);
        Document stats = executionStatsOf(explained);

        // No index covers a case-insensitive infix regex on "name", so every document in
        // the collection is examined regardless of how the planner labels the stage.
        assertThat(plan.toJson()).contains("COLLSCAN");
        assertThat(stats.getInteger("totalDocsExamined")).isGreaterThanOrEqualTo(FILLER_SPACES);
    }

    @Test
    @DisplayName("the public search API returns the same single match the plan proves was examined")
    void searchReturnsTheMatch() {
        SpaceSearch.Result result = spaceSearch.search(new SpaceSearch.Filters("302", null, null, null, null, null), 0, 20);

        assertThat(result.totalElements()).isEqualTo(1);
        assertThat(result.content()).extracting(SpaceDocument::code).containsExactly("302");
    }

    // ---------------------------------------------------------------------------------
    // Helpers
    // ---------------------------------------------------------------------------------

    /** Runs MongoDB's own {@code explain} over a query built exactly as the service builds it. */
    private Document explain(Query query) {
        Document find = new Document("find", "spaces").append("filter", query.getQueryObject());

        if (!query.getSortObject().isEmpty()) {
            find.append("sort", query.getSortObject());
        }
        if (query.getSkip() > 0) {
            find.append("skip", query.getSkip());
        }
        if (query.getLimit() > 0) {
            find.append("limit", query.getLimit());
        }

        return mongoTemplate.getDb().runCommand(
                new Document("explain", find).append("verbosity", "executionStats"));
    }

    private static Document winningPlanOf(Document explained) {
        return explained.get("queryPlanner", Document.class).get("winningPlan", Document.class);
    }

    private static Document executionStatsOf(Document explained) {
        return explained.get("executionStats", Document.class);
    }
}
