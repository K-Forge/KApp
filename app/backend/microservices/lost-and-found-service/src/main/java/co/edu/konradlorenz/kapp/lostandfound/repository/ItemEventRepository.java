package co.edu.konradlorenz.kapp.lostandfound.repository;

import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItemEvent;
import org.springframework.data.repository.Repository;

import java.util.List;

/** The history only grows: it can be written and read, never changed or removed. */
public interface ItemEventRepository extends Repository<StoredItemEvent, String> {

    StoredItemEvent insert(StoredItemEvent event);

    List<StoredItemEvent> findByItemIdOrderByAtAscIdAsc(String itemId);
}
