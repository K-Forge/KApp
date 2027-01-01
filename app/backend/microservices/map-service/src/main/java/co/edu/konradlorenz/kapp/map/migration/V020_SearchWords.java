package co.edu.konradlorenz.kapp.map.migration;

import co.edu.konradlorenz.kapp.map.service.SearchWords;
import com.mongodb.client.MongoCollection;
import io.mongock.api.annotations.ChangeUnit;
import io.mongock.api.annotations.Execution;
import io.mongock.api.annotations.RollbackExecution;
import org.bson.Document;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.data.domain.Sort;
import org.springframework.data.mongodb.core.MongoTemplate;
import org.springframework.data.mongodb.core.index.Index;

import java.util.List;

/**
 * Gives the spaces already stored the words the search matches on, and indexes them (#555).
 *
 * <p>Runs at every start and writes only what differs: after going back to an older version, which
 * saves a space without its words, the next start puts them back. Nothing else of the space changes,
 * its {@code updatedAt} included. {@link V021_DropSearchTextIndex} drops the old text index.
 */
@ChangeUnit(id = "map-search-words-v020", order = "020", author = "kapp", runAlways = true)
public class V020_SearchWords {

    private static final Logger log = LoggerFactory.getLogger(V020_SearchWords.class);

    @Execution
    public void execute(MongoTemplate mongo) {
        mongo.indexOps("spaces").createIndex(
                new Index().on(SearchWords.FIELD, Sort.Direction.ASC).named("ix_spaces_search_words"));
        MongoCollection<Document> spaces = mongo.getCollection("spaces");
        int written = 0;
        for (Document space : spaces.find()) {
            List<String> words = SearchWords.ofSpace(space.getString("doorCode"), space.getString("name"),
                    space.getList("aliases", String.class));
            if (!words.equals(space.get(SearchWords.FIELD))) {
                spaces.updateOne(new Document("_id", space.get("_id")),
                        new Document("$set", new Document(SearchWords.FIELD, words)));
                written++;
            }
        }
        log.info("Search words: {} space(s) written now", written);
    }

    /** Nothing to undo: an older version ignores the field. */
    @RollbackExecution
    public void rollback(MongoTemplate mongo) {
        // Nothing to undo.
    }
}
