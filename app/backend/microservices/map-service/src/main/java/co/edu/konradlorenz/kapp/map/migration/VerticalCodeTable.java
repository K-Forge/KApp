package co.edu.konradlorenz.kapp.map.migration;

import java.util.ArrayList;
import java.util.List;
import java.util.stream.IntStream;

/**
 * Which spaces of the surveyed campus are the same stair, lift or ramp on every floor (#213).
 *
 * <p>It is the table of the data comment on the issue, checked on 2026-12-24 against the snapshot
 * by name and by the box each space takes on its floor's drawing. A name alone is not enough: tie
 * two floors only when the names agree and the boxes do not contradict them. When in doubt a space
 * is left out, and the directions then name only its floor. A wrong tie sends people to the wrong
 * stair, so nothing is added here that the issue does not list.
 *
 * <p>Left out on purpose, until somebody checks them in the building: CPC1's P1 stairs, whose names
 * are swapped against the other floors'; whether EC's {@code EC-ESC-A} and {@code EC-ESC-B} are one
 * stair; EC's {@code P5-ESC-NORTE}, {@code P2-24}, {@code P1-ASC-NORTE}, {@code P1-AUD-ESCALERA} and
 * the Carrera 9A exit; JAAB's {@code MEZZ-ESC}; BI's {@code P1-04} and {@code P2-31}; MU's
 * {@code P0-10} and {@code P1-ESC-EXTERIOR}.
 *
 * <p>The snapshot carries the same values ({@code db/seed/map/*.json}), so a database loaded from
 * it and one that went through {@link V018_VerticalCodes} end up the same.
 */
final class VerticalCodeTable {

    /** One stair, lift or ramp: its code, its building, and the code of its space on each floor. */
    record Core(String building, String verticalCode, List<String> spaces) {
    }

    static final List<Core> CORES = cores();

    private VerticalCodeTable() {
    }

    private static List<Core> cores() {
        List<Core> cores = new ArrayList<>();
        // Edificio Central: lifts and stairs that stand on the same box from P1 to P8.
        cores.add(floors("EC", "EC-ASC-CENTRAL", 1, 8, "-ASC-CENTRAL"));
        cores.add(floors("EC", "EC-ASC-BANOS", 1, 8, "-ASC-BANOS"));
        cores.add(floors("EC", "EC-ESC-PRINCIPAL", 1, 8, "-ESC-PRINCIPAL"));
        // P1's box is beside the others', not on them, and P8's is not drawn: the names agree.
        cores.add(floors("EC", "EC-ESC-EMERGENCIA", 1, 8, "-ESC-EMERGENCIA"));
        // Unidentified stairs, tied only where the box is the same.
        cores.add(new Core("EC", "EC-ESC-A", List.of("P1-12", "P2-14")));
        cores.add(new Core("EC", "EC-ESC-B", List.of("P3-12", "P4-07", "P5-07")));
        cores.add(new Core("EC", "EC-ESC-C", List.of("P3-18", "P4-14", "P5-14")));
        // Bienestar Institucional.
        cores.add(floors("BI", "BI-ASC", 1, 5, "-ASC"));
        cores.add(floors("BI", "BI-ESC", 1, 5, "-ESC"));
        // Centro de Investigaciones Juan Alberto Aragón Bateman; its mezzanine stair is not tied.
        cores.add(floors("JAAB", "JAAB-ASC", 1, 6, "-ASC"));
        cores.add(floors("JAAB", "JAAB-ESC", 1, 6, "-ESC"));
        // Centro de Psicología Clínica 1: P1's two stairs are not tied, see above.
        cores.add(floors("CPC1", "CPC1-ASC", 1, 5, "-ASC"));
        cores.add(floors("CPC1", "CPC1-ESC-PRINCIPAL", 2, 5, "-ESC-PRINCIPAL"));
        cores.add(floors("CPC1", "CPC1-ESC-EMERGENCIA", 2, 5, "-ESC-EMERGENCIA"));
        // Casa Medio Universitario, whose lowest floor is P0.
        cores.add(new Core("MU", "MU-ESC", List.of("P0-ESC", "P1-ESC", "P2-ESC")));
        return List.copyOf(cores);
    }

    /** A core whose space on floor N is {@code PN + suffix}, for N from {@code from} to {@code to}. */
    private static Core floors(String building, String verticalCode, int from, int to, String suffix) {
        return new Core(building, verticalCode,
                IntStream.rangeClosed(from, to).mapToObj(n -> "P" + n + suffix).toList());
    }
}
