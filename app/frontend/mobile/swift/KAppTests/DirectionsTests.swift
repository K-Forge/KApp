import Foundation
import Testing
@testable import KApp

/// A map that answers directions from a script and remembers what it was asked.
@MainActor
private final class DirectionsMap: MapService {
    var answers: [Result<Directions, APIError>]
    private(set) var asked: [String] = []

    init(_ answers: Result<Directions, APIError>...) { self.answers = answers }

    func directions(to room: String, building: String, stepFree: Bool) async throws -> Directions {
        asked.append("\(building)/\(room)/\(stepFree)")
        return try (answers.count > 1 ? answers.removeFirst() : answers[0]).get()
    }

    func space(room: String, buildingCode: String) async throws -> SpaceDetail { throw APIError.notFound }
    func buildings() async throws -> [Building] { [] }
    func searchSpaces(query: String?, type: String?, page: Int, size: Int) async throws -> SpacePage { throw APIError.notFound }
    func spaceTypes() async throws -> [SpaceType] { throw APIError.notFound }
    func floor(building: String, floor: String, etag: String?) async throws -> Conditional<FloorPlan> { throw APIError.notFound }
}

@MainActor
struct DirectionsTests {
    private func demo(_ name: String) throws -> Directions {
        try JSONDecoder().decode(Directions.self, from: MapFixtures.demo("directions/\(name).json"))
    }

    private func json(_ text: String) throws -> Directions {
        try JSONDecoder().decode(Directions.self, from: Data(text.utf8))
    }

    private func body(precision: String = "ROOM", stepFree: String = "UNKNOWN", steps: String = "[]", door: String = "\"405\"", address: String = "\"Cra. 9\"") -> String {
        """
        {"destination":{"spaceCode":"405","doorCode":\(door),"name":"Aula 405","buildingCode":"EC","buildingName":"Edificio Central",
        "buildingAddress":\(address),"floorCode":"P4","floorName":"Piso 4","floorLevel":4,"wing":"C"},
        "precision":"\(precision)","stepFree":"\(stepFree)","steps":\(steps),"extra":{"anything":1}}
        """
    }

    // MARK: the answer is read whole

    @Test func theWholeAnswerIsReadAndExtraFieldsAreIgnored() throws {
        let d = try demo("EC-405")
        #expect(d.destination.buildingName == "Edificio Central")
        #expect(d.precision == .wing)
        #expect(d.steps.count >= 3)
        #expect(try json(body()).precision == .room)
    }

    @Test func spanishSentencesUseTheNamesTheMapSent() throws {
        let lines = try demo("EC-405").lines(stepFreeAsked: false)
        #expect(lines.steps.contains { $0.hasPrefix("Entra por Entrada norte o Entrada sur") })
        #expect(lines.steps.contains { $0.contains("Ve de Piso 1 a Piso 4.") && $0.contains("Puedes usar:") })
        #expect(lines.steps.last?.contains("Piso 4") == true)
        #expect(lines.precision == "Sabemos el piso y el ala, pero no el lugar exacto del salón.")
    }

    @Test func anEntranceNotRecordedIsSaidAsNotRecorded() throws {
        let d = try json(body(steps: #"[{"kind":"ENTER","buildingCode":"EC","entrances":[]}]"#))
        #expect(d.lines(stepFreeAsked: false).steps == ["Entra al edificio. El mapa aún no tiene registrada su entrada."])
    }

    @Test func orBecomesUBeforeOAndHo() {
        #expect(DirectionsText.alternatives(["Escalera", "Ascensor"]) == "Escalera o Ascensor")
        #expect(DirectionsText.alternatives(["Ascensor", "Oriente"]) == "Ascensor u Oriente")
        #expect(DirectionsText.alternatives(["Rampa", "Hornillo"]) == "Rampa u Hornillo")
        #expect(DirectionsText.alternatives(["a", "b", "c"]) == "a, b o c")
        #expect(DirectionsText.alternatives(["a"]) == "a")
    }

    @Test(arguments: [("ROOM", "El salón está ubicado en el plano."),
                      ("WING", "Sabemos el piso y el ala, pero no el lugar exacto del salón."),
                      ("FLOOR", "Sabemos el piso, pero no el lugar exacto del salón."),
                      ("BUILDING", "Solo sabemos el edificio, no el piso ni el lugar del salón.")])
    func eachPrecisionIsSaidInItsOwnWords(code: String, said: String) throws {
        #expect(try json(body(precision: code)).lines(stepFreeAsked: false).precision == said)
    }

    @Test func aRoomWithoutDoorCodeUsesItsName() throws {
        let step = #"[{"kind":"FIND_SPACE","floorCode":"P4"}]"#
        let d = try json(body(precision: "FLOOR", steps: step, door: "null"))
        #expect(d.lines(stepFreeAsked: false).steps.last == "Aula 405 está en Piso 4.")
        let withDoor = try json(body(precision: "FLOOR", steps: step))
        #expect(withDoor.lines(stepFreeAsked: false).steps.last == "El salón 405 está en Piso 4.")
    }

    @Test func aWingNameIsTheMapsWhenGivenAndTheCodeOtherwise() throws {
        let d = try json(body(steps: #"[{"kind":"FIND_SPACE","floorCode":"P4","wing":"C"}]"#))
        #expect(d.lines(stepFreeAsked: false).steps.last == "Busca el salón 405 en Piso 4, ala C.")
        #expect(d.lines(stepFreeAsked: false, wingName: "Ala norte").steps.last == "Busca el salón 405 en Piso 4, Ala norte.")
    }

    @Test func theWalkEstimateGoesOnTheWalkingStepAndOnlyWhenThereIsOne() throws {
        let walking = #"[{"kind":"WALK_TO_BUILDING","buildingCode":"EC"}]"#
        let with = try json(body(steps: walking).replacingOccurrences(of: #""steps""#, with: #""walk":{"metres":300,"minutes":4},"steps""#))
        #expect(with.lines(stepFreeAsked: false).steps[0].hasSuffix("Son aprox. 4 min caminando."))
        let without = try json(body(steps: walking))
        #expect(!without.lines(stepFreeAsked: false).steps[0].contains("min caminando"))
    }

    // MARK: what is not known is never a promise

    @Test func stepFreeUnknownIsNeverAPromise() throws {
        let unknown = try json(body(stepFree: "UNKNOWN"))
        #expect(unknown.lines(stepFreeAsked: false).stepFree == nil)
        #expect(unknown.lines(stepFreeAsked: true).stepFree == "Nadie ha comprobado todavía que todo el camino sea sin escaleras.")
        #expect(try json(body(stepFree: "YES")).lines(stepFreeAsked: false).stepFree == "Se puede llegar sin escaleras.")
        #expect(try json(body(stepFree: "NO")).lines(stepFreeAsked: true).stepFree == "Para llegar hay que usar escaleras.")
    }

    @Test func whatTheAppDoesNotKnowIsReadWithoutFailing() throws {
        let d = try json(body(precision: "SOMETHING_NEW", stepFree: "MAYBE", steps: #"[{"kind":"TELEPORT"}]"#, address: #""  ""#))
        #expect(d.precision == .building)
        #expect(d.stepFree == .unknown)
        #expect(d.lines(stepFreeAsked: false).steps == ["Hay un paso más que esta versión de KApp no sabe explicar."])
        let walk = try json(body(steps: #"[{"kind":"WALK_TO_BUILDING"}]"#))
        #expect(walk.lines(stepFreeAsked: false).steps[0] == "Camina hasta Edificio Central.")
    }

    @Test func theDemoAnswersOfAndroidAreAllRead() throws {
        for name in ["EC-405", "EC-405.stepfree", "EC-405.walk", "EC-508", "EC-508.stepfree",
                     "MU-P2-SALA-COMPUTO-1", "MU-P2-SALA-COMPUTO-1.stepfree"] {
            let d = try demo(name)
            #expect(!d.lines(stepFreeAsked: true).steps.isEmpty, "\(name)")
        }
    }

    // MARK: the model

    private func target() -> SpaceTarget { SpaceTarget(buildingCode: "EC", floorCode: "P4", code: "405") }

    @Test func theModelAsksForTheRoomOfTheBuildingAndReadsTheAnswer() async throws {
        let map = DirectionsMap(.success(try demo("EC-405")))
        let model = DirectionsModel(map: map, target: target())
        await model.load()
        #expect(map.asked == ["EC/405/false"])
        guard case .found = model.state else { Issue.record("expected found, got \(model.state)"); return }
    }

    @Test func theSwitchAsksAgainWithStepFree() async throws {
        let map = DirectionsMap(.success(try demo("EC-405")), .success(try demo("EC-405.stepfree")))
        let model = DirectionsModel(map: map, target: target())
        await model.load()
        await model.setStepFree(true)
        #expect(map.asked == ["EC/405/false", "EC/405/true"])
        #expect(model.stepFree)
    }

    @Test(arguments: [(APIError.notFound, DirectionsModel.State.notOnMap), (.offline, .offline), (.forbidden, .failed)])
    func eachWayTheReadEndsIsItsOwnState(error: APIError, state: DirectionsModel.State) async {
        let model = DirectionsModel(map: DirectionsMap(.failure(error)), target: target())
        await model.load()
        #expect(model.state == state)
    }

    @Test func aRetryAfterAFailureReadsTheAnswer() async throws {
        let map = DirectionsMap(.failure(.offline), .success(try demo("EC-405")))
        let model = DirectionsModel(map: map, target: target())
        await model.load()
        #expect(model.state == .offline)
        await model.load()
        guard case .found = model.state else { Issue.record("expected found"); return }
    }
}
