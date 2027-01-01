package co.edu.konradlorenz.kapp.map.migration;

import io.mongock.api.annotations.ChangeUnit;
import io.mongock.api.annotations.Execution;
import io.mongock.api.annotations.RollbackExecution;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.index.IndexInfo;
import org.springframework.data.mongodb.core.index.TextIndexDefinition.TextIndexDefinitionBuilder;

/**
 * Drops the text index {@code tx_spaces_search}. Since #555 the search matches on the words of {@link V020_SearchWords}
 * and no query asks for a text search, so the index only cost a write on every save.
 */
@ChangeUnit(id = "map-drop-search-text-index-v021", order = "021", author = "kapp")
public class V021_DropSearchTextIndex {

    private static final String NAME = "tx_spaces_search";

    @Execution
    public void execute(MongoTemplate mongo) {
        if (exists(mongo)) {
            mongo.indexOps("spaces").dropIndex(NAME);
        }
    }

    /** Puts it back as {@link V004_MapModelV2} made it, for a version that still searches by text. */
    @RollbackExecution
    public void rollback(MongoTemplate mongo) {
        if (!exists(mongo)) {
            mongo.indexOps("spaces").createIndex(new TextIndexDefinitionBuilder()
                    .named(NAME)
                    .withDefaultLanguage("spanish")
                    .onField("doorCode", 5F)
                    .onField("name", 3F)
                    .onField("aliases", 2F)
                    .build());
        }
    }

    private static boolean exists(MongoTemplate mongo) {
        return mongo.indexOps("spaces").getIndexInfo().stream().map(IndexInfo::getName).anyMatch(NAME::equals);
    }
}
