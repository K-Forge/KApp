import Foundation

/// A place of the map as the lists of lost objects and of damage reports show it: the map's own codes with their
/// names, read from the map's files.
struct DemoPlaces {
    typealias JSON = [String: Any]

    let files: DemoFiles

    /// The place as the lists show it, with the names the map has, or nil when the building, floor or room is not there.
    func view(_ asked: JSON?) -> JSON? {
        guard let building = asked?["buildingCode"] as? String, !building.isEmpty else { return nil }
        let floorCode = (asked?["floorCode"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let spaceCode = (asked?["spaceCode"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        guard files.list("get/api/map/buildings").contains(building) else { return nil }
        guard let floorCode else {
            guard spaceCode == nil else { return nil }
            let name = (try? JSONSerialization.jsonObject(with: files.read("get/api/map/buildings.json") ?? Data())) as? [JSON]
            return ["buildingCode": building, "buildingName": name?.first { $0["code"] as? String == building }?["name"] as? String ?? building,
                    "floorCode": NSNull(), "floorName": NSNull(), "spaceCode": NSNull(), "spaceName": NSNull()]
        }
        guard let data = files.read("get/api/map/buildings/\(building)/floors/\(floorCode).json"),
              let floor = (try? JSONSerialization.jsonObject(with: data)) as? JSON else { return nil }
        var spaceName: Any = NSNull()
        if let spaceCode {
            guard let space = (floor["spaces"] as? [JSON])?.first(where: { $0["code"] as? String == spaceCode }) else { return nil }
            spaceName = space["name"] as? String ?? spaceCode
        }
        return [
            "buildingCode": building, "buildingName": floor["buildingName"] as? String ?? building,
            "floorCode": floorCode, "floorName": floor["name"] as? String ?? floorCode,
            "spaceCode": spaceCode.map { $0 as Any } ?? NSNull(), "spaceName": spaceName,
        ]
    }
}
