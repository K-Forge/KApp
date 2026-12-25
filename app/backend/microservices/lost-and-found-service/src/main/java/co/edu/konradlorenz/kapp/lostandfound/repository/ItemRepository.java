package co.edu.konradlorenz.kapp.lostandfound.repository;

import co.edu.konradlorenz.kapp.lostandfound.domain.StoredItem;
import org.springframework.data.repository.Repository;

import java.util.Optional;

/**
 * Deliberately not a {@code CrudRepository}: that brings {@code delete*}. An object is never removed, and an
 * architecture test fails if a repository method could.
 */
public interface ItemRepository extends Repository<StoredItem, String> {

    StoredItem save(StoredItem item);

    Optional<StoredItem> findById(String id);
}
