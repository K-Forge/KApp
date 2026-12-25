package co.edu.konradlorenz.kapp.lostandfound.repository;

import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItem;
import org.springframework.data.repository.Repository;

import java.util.Optional;

/**
 * Deliberately not a {@code CrudRepository}: that brings {@code delete*}. An object is never removed, and an
 * architecture test fails if a repository method could. There is no {@code save}: a change to an existing object is
 * an update of the fields it changes (see {@code ClaimTransitions}), because a save writes the whole record and would
 * drop fields the record does not know, such as {@code claimsSent}.
 */
public interface ItemRepository extends Repository<StoredItem, String> {

    /** A new object. {@code insert}, never {@code save}: a hand-in must not be able to replace another object. */
    StoredItem insert(StoredItem item);

    Optional<StoredItem> findById(String id);
}
