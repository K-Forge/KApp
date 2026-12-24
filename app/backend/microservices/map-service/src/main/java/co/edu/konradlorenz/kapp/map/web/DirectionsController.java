package co.edu.konradlorenz.kapp.map.web;

import co.edu.konradlorenz.kapp.map.service.DirectionsService;
import co.edu.konradlorenz.kapp.map.web.dto.DirectionsResponse;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/** Directions to a space (map 3.10.0, #300): steps and how precise they are, never sentences. */
@RestController
@RequestMapping("/api/map/directions")
@Validated
@Tag(name = "Directions", description = "How to get to a space, in steps, with how precisely each is known.")
public class DirectionsController {

    private final DirectionsService directions;

    public DirectionsController(DirectionsService directions) {
        this.directions = directions;
    }

    @GetMapping
    @Operation(summary = "How to get to a space, in steps, with how precise they are",
            description = "Steps from the entrance of the space's building, or from fromBuilding, to the space "
                    + "(toBuilding is required: the same code exists in more than one building). Data only: no "
                    + "sentences and no line on the plan. Allowed roles: ROLE_GUEST, ROLE_STUDENT, "
                    + "ROLE_PROFESSOR, ROLE_STAFF, ROLE_UNASSIGNED, ROLE_ADMIN.")
    public DirectionsResponse get(
            @RequestParam @NotBlank @Size(max = 20) String to,
            @RequestParam @NotBlank @Size(max = 10) String toBuilding,
            @RequestParam(required = false) @Size(min = 1, max = 10) String fromBuilding,
            @RequestParam(required = false) @Size(min = 1, max = 20) String from,
            @RequestParam(defaultValue = "false") boolean stepFree) {
        return directions.directions(to, toBuilding, fromBuilding, from, stepFree);
    }
}
