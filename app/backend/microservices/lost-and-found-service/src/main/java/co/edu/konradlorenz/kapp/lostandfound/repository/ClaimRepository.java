package co.edu.konradlorenz.kapp.lostandfound.repository;

import co.edu.konradlorenz.kapp.lostandfound.domain.StoredClaim;
import org.springframework.data.repository.Repository;

import java.util.Optional;

/** Like the others, not a {@code CrudRepository}: a claim is closed, never removed. */
public interface ClaimRepository extends Repository<StoredClaim, String> {

    StoredClaim insert(StoredClaim claim);

    Optional<StoredClaim> findById(String id);
}
