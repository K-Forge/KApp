package co.edu.konradlorenz.kapp.map.service;

import co.edu.konradlorenz.kapp.common.error.ResourceNotFoundException;
import co.edu.konradlorenz.kapp.map.domain.Accessibility;
import co.edu.konradlorenz.kapp.map.domain.BuildingDocument;
import co.edu.konradlorenz.kapp.map.domain.BuildingRepository;
import co.edu.konradlorenz.kapp.map.domain.Floor;
import co.edu.konradlorenz.kapp.map.domain.SpaceDocument;
import co.edu.konradlorenz.kapp.map.domain.SpaceRepository;
import co.edu.konradlorenz.kapp.map.web.dto.DirectionsResponse;
import co.edu.konradlorenz.kapp.map.web.dto.DirectionsResponse.Destination;
import co.edu.konradlorenz.kapp.map.web.dto.DirectionsResponse.Option;
import co.edu.konradlorenz.kapp.map.web.dto.DirectionsResponse.Precision;
import co.edu.konradlorenz.kapp.map.web.dto.DirectionsResponse.Step;
import co.edu.konradlorenz.kapp.map.web.dto.DirectionsResponse.StepFree;
import org.springframework.stereotype.Service;

import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Optional;
import java.util.stream.Collectors;

/**
 * Directions to a space, built from what the map knows and nothing else (ADR 0011, #300).
 *
 * <p>The answer is a list of steps, not a path: the plans have no doors or walkways to draw one from. Every
 * step carries data and no sentence, and what is not known is said, not filled in: {@code precision} says
 * how exactly the space is placed, and {@code stepFree} stays {@code UNKNOWN} until somebody has checked.
 *
 * <h2>Where the person starts</h2>
 * From outside, at the destination building's entrance, which is the floor of its lowest {@code ENTRANCE} space; a building
 * that records none starts at its lowest floor from level 0 up. From another building the walk comes first. From
 * the same building the person is already inside, so there is no walk and no {@code ENTER}: they start on the
 * floor of the space they name in {@code from}, and without one the answer is the destination alone, because
 * where they are is not known and is not guessed.
 *
 * <h2>Stairs and lifts</h2>
 * A core is named only when the same {@code verticalCode} stands on both floors of the trip. Cores are never
 * chained: two stairs that each reach one floor of the trip give no step, and the client says only the floor.
 * Several that serve come in a fixed order that is not a recommendation: lifts, ramps, stairs, any other type,
 * then {@code verticalCode}.
 *
 * <h2>When the answer is only the building</h2>
 * A space of the invented placeholder campus has an invented floor and wing, so nothing finer than its building
 * is promised. So is a space whose floor its building does not have.
 */
@Service
public class DirectionsService {

    static final String ENTRANCE = "ENTRANCE";
    static final String ELEVATOR = "ELEVATOR";
    static final String RAMP = "RAMP";
    static final String STAIRS = "STAIRS";

    /** The order options come in; any other type goes after these, by its code. */
    private static final List<String> TYPE_ORDER = List.of(ELEVATOR, RAMP, STAIRS);

    private final BuildingRepository buildings;
    private final SpaceRepository spaces;

    public DirectionsService(BuildingRepository buildings, SpaceRepository spaces) {
        this.buildings = buildings;
        this.spaces = spaces;
    }

    public DirectionsResponse directions(String to, String toBuilding, String fromBuilding, String from,
                                         boolean stepFreeOnly) {
        BuildingDocument building = requireBuilding(toBuilding);
        Optional<BuildingDocument> origin = fromBuilding == null || fromBuilding.isBlank()
                ? Optional.empty() : Optional.of(requireBuilding(fromBuilding));
        SpaceDocument space = requireSpace(building, to);

        boolean sameBuilding = origin.isPresent() && origin.get().id().equals(building.id());
        List<SpaceDocument> inBuilding = spaces.findByBuildingId(building.id());
        Optional<Floor> destinationFloor = building.floor(space.floorCode());
        Precision precision = precisionOf(space, building, destinationFloor.isPresent());

        // Where the trip starts. From outside: the entrance floor. From inside: the floor of the space the
        // person says they are in, and nowhere at all when they say nothing: that is not guessed.
        Optional<Floor> entranceFloor = entranceFloor(building, inBuilding);
        Optional<Floor> startFloor = entranceFloor;
        Accessibility startAccess = entranceFloor.map(Floor::accessibility).orElse(Accessibility.UNKNOWN);
        if (sameBuilding) {
            startFloor = Optional.empty();
            startAccess = Accessibility.UNKNOWN;
            if (from != null && !from.isBlank()) {
                SpaceDocument start = requireSpace(building, from);
                startFloor = building.floor(start.floorCode());
                startAccess = startFloor.map(start::effectiveAccessibility).orElse(Accessibility.UNKNOWN);
            }
        }

        List<Step> steps = new ArrayList<>();
        DirectionsResponse.Walk walk = null;
        if (origin.isPresent() && !sameBuilding) {
            BuildingDocument other = origin.get();
            steps.add(Step.walkToBuilding(other.code(), building.code(), building.address()));
            walk = WalkEstimate.between(other.footprint(), building.footprint())
                    .map(w -> new DirectionsResponse.Walk(w.metres(), w.minutes())).orElse(null);
        }
        if (!sameBuilding) {
            steps.add(Step.enter(building.code(), entranceFloor.map(Floor::code).orElse(null),
                    entranceFloor.map(Floor::name).orElse(null), entrances(inBuilding, entranceFloor)));
        }

        List<Option> options = List.of();
        if (precision != Precision.BUILDING && startFloor.isPresent() && destinationFloor.isPresent()
                && !startFloor.get().code().equals(space.floorCode())) {
            options = coresBetween(inBuilding, startFloor.get().code(), space.floorCode());
            List<Option> listed = stepFreeOnly ? options.stream().filter(DirectionsService::isStepFree).toList() : options;
            if (!listed.isEmpty()) {
                steps.add(Step.takeVertical(startFloor.get().code(), startFloor.get().name(),
                        space.floorCode(), destinationFloor.get().name(), listed));
            }
        }

        boolean known = precision != Precision.BUILDING;
        steps.add(Step.findSpace(space.code(), known ? space.floorCode() : null, known ? space.wing() : null));

        return new DirectionsResponse(
                new Destination(space.code(), space.doorCode(), space.name(), building.code(), building.name(),
                        building.address(), known ? space.floorCode() : null,
                        known ? destinationFloor.map(Floor::name).orElse(null) : null,
                        known ? space.floorLevel() : null, known ? space.wing() : null),
                precision, walk, List.copyOf(steps),
                stepFree(precision, startAccess, startFloor, destinationFloor, space, options));
    }

    private SpaceDocument requireSpace(BuildingDocument building, String code) {
        return spaces.findByBuildingIdAndCode(building.id(), code)
                .or(() -> spaces.findByBuildingIdAndDoorCode(building.id(), code))
                .orElseThrow(() -> new ResourceNotFoundException("Space", code));
    }

    private static Precision precisionOf(SpaceDocument space, BuildingDocument building, boolean floorExists) {
        if (space.placeholder() || building.placeholder() || !floorExists) {
            return Precision.BUILDING;
        }
        if (space.isPlaced()) {
            return Precision.ROOM;
        }
        return space.wing() != null && !space.wing().isBlank() ? Precision.WING : Precision.FLOOR;
    }

    /** The floor of the lowest entrance; without one, the lowest floor from level 0 up, else the lowest. */
    private static Optional<Floor> entranceFloor(BuildingDocument building, List<SpaceDocument> inBuilding) {
        Optional<Floor> byEntrance = inBuilding.stream()
                .filter(space -> ENTRANCE.equals(space.typeCode()))
                .sorted(Comparator.comparingDouble(SpaceDocument::floorLevel).thenComparing(SpaceDocument::code))
                .map(space -> building.floor(space.floorCode()))
                .flatMap(Optional::stream)
                .findFirst();
        if (byEntrance.isPresent()) {
            return byEntrance;
        }
        return building.floors().stream().filter(floor -> floor.level() >= 0).findFirst()
                .or(() -> building.floors().stream().findFirst());
    }

    private static List<DirectionsResponse.Entrance> entrances(List<SpaceDocument> inBuilding, Optional<Floor> floor) {
        if (floor.isEmpty()) {
            return List.of();
        }
        return inBuilding.stream()
                .filter(space -> ENTRANCE.equals(space.typeCode()) && floor.get().code().equals(space.floorCode()))
                .sorted(Comparator.comparing(SpaceDocument::code))
                .map(space -> new DirectionsResponse.Entrance(space.code(), space.name())).toList();
    }

    /** Every core whose same {@code verticalCode} stands on both floors, in the contract's fixed order. */
    private static List<Option> coresBetween(List<SpaceDocument> inBuilding, String fromFloor, String toFloor) {
        Map<String, List<SpaceDocument>> byCore = inBuilding.stream()
                .filter(space -> space.verticalCode() != null && !space.verticalCode().isBlank())
                .collect(Collectors.groupingBy(space -> space.verticalCode().toUpperCase(Locale.ROOT)));
        List<Option> options = new ArrayList<>();
        for (List<SpaceDocument> stops : byCore.values()) {
            Optional<SpaceDocument> from = stops.stream().filter(s -> fromFloor.equals(s.floorCode())).findFirst();
            Optional<SpaceDocument> to = stops.stream().filter(s -> toFloor.equals(s.floorCode())).findFirst();
            if (from.isPresent() && to.isPresent()) {
                options.add(new Option(from.get().verticalCode(), from.get().typeCode(), from.get().name(),
                        from.get().code(), to.get().code()));
            }
        }
        options.sort(Comparator.comparingInt((Option option) -> typeRank(option.typeCode()))
                .thenComparing(option -> TYPE_ORDER.contains(option.typeCode()) ? "" : option.typeCode())
                .thenComparing(Option::verticalCode));
        return List.copyOf(options);
    }

    private static int typeRank(String typeCode) {
        int rank = TYPE_ORDER.indexOf(typeCode);
        return rank < 0 ? TYPE_ORDER.size() : rank;
    }

    private static boolean isStepFree(Option option) {
        return ELEVATOR.equals(option.typeCode()) || RAMP.equals(option.typeCode());
    }

    /**
     * {@code NO} when the entrance floor or the destination is stairs-only; {@code YES} when both are step-free
     * and either they are one floor or a lift or ramp serves both; {@code UNKNOWN} otherwise. A floor nobody has
     * checked is {@code UNKNOWN}, and so is a trip whose only cores are stairs: a lift may exist that is not tied.
     */
    private static StepFree stepFree(Precision precision, Accessibility arrival, Optional<Floor> startFloor,
                                     Optional<Floor> destinationFloor, SpaceDocument space, List<Option> options) {
        if (precision == Precision.BUILDING || destinationFloor.isEmpty()) {
            return StepFree.UNKNOWN;
        }
        Accessibility destination = space.effectiveAccessibility(destinationFloor.get());
        if (arrival == Accessibility.STAIRS_ONLY || destination == Accessibility.STAIRS_ONLY) {
            return StepFree.NO;
        }
        boolean oneFloor = startFloor.map(f -> f.code().equals(space.floorCode())).orElse(false);
        boolean liftOrRamp = options.stream().anyMatch(DirectionsService::isStepFree);
        if (arrival == Accessibility.STEP_FREE && destination == Accessibility.STEP_FREE && (oneFloor || liftOrRamp)) {
            return StepFree.YES;
        }
        return StepFree.UNKNOWN;
    }

    private BuildingDocument requireBuilding(String code) {
        return buildings.findByCode(code).orElseThrow(() -> new ResourceNotFoundException("Building", code));
    }
}
