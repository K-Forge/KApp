package co.edu.konradlorenz.kapp.map.service;

import co.edu.konradlorenz.kapp.map.domain.SpaceDocument;
import org.bson.Document;
import org.springframework.data.mongodb.core.mapping.event.BeforeSaveCallback;
import org.springframework.stereotype.Component;

/**
 * Writes {@link SearchWords#FIELD} on every space that is saved or inserted: created, edited, laid
 * out, seeded or merged. It goes into the stored document only, never into {@link SpaceDocument}.
 * An update of single fields does not pass here: whoever updates a door code, a name or the aliases
 * that way has to write the words too.
 */
@Component
class SearchWordsOnSave implements BeforeSaveCallback<SpaceDocument> {

    @Override
    public SpaceDocument onBeforeSave(SpaceDocument space, Document document, String collection) {
        document.put(SearchWords.FIELD, SearchWords.ofSpace(space.doorCode(), space.name(), space.aliases()));
        return space;
    }
}
