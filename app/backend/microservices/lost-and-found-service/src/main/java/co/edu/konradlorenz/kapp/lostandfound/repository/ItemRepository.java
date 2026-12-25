package co.edu.konradlorenz.kapp.lostandfound.repository;

import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItem;
import org.springframework.data.repository.Repository;

import java.util.Optional;

/**
 * Deliberately not a {@code CrudRepository}: that brings {@code delete*}. An object is never removed, and an
 * architecture test fails if a repository method could.
 */
public interface ItemRepository extends Repository<StoredItem, String> {

    /** A new object. {@code insert}, never {@code save}: a hand-in must not be able to replace another object. */
    StoredItem insert(StoredItem item);

    /** Changes to an existing object (a claim reserving it, its delivery) arrive with those steps. */
    StoredItem save(StoredItem item);

    Optional<StoredItem> findById(String id);
}
