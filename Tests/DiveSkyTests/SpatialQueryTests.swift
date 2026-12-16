import CoreGraphics
import DiveSkyCore
import Testing

private let searchField = Control(id: 1, role: "AXTextField", name: "Search")
private let find = Control(id: 2, role: "AXButton", name: "Find")
private let clear = Control(id: 3, role: "AXButton", name: "Clear")

private func box(_ x: Int, _ y: Int) -> CGRect { CGRect(x: x, y: y, width: 80, height: 24) }

@Test func resolveRelativeControlAlongEachAxis() throws {
    for (relation, target) in [("next to", box(190, 100)), ("beside", box(10, 100)),
                               ("left of", box(10, 100)), ("to the right of", box(200, 100)),
                               ("above", box(100, 60)), ("below", box(100, 140))] {
        let query = try #require(ControlQuery("the button \(relation) Search").spatial)
        let match = query.resolve(among: [searchField, find, clear]) {
            [1: box(100, 100), 2: target, 3: box(600, 500)][$0.id]
        }
        #expect(match == find)
    }
}

@Test func spatialResolutionDeclinesTiesAndIncompleteEvidence() throws {
    let query = try #require(ControlQuery("button next to Search").spatial)
    let controls = [searchField, find, clear]
    for other in [box(10, 100), box(8, 100), nil] {
        let match = query.resolve(among: controls) {
            if $0 == searchField { return box(100, 100) }
            return $0 == find ? box(190, 100) : other
        }
        #expect(match == nil)
    }
    let duplicate = Control(id: 4, role: "AXButton", name: "Search")
    #expect(query.resolve(among: controls + [duplicate]) { $0 == find ? box(190, 100) : box(100, 100) } == nil)
    #expect(query.resolve(among: [searchField, find]) { $0 == find ? box(500, 100) : box(100, 100) } == nil)
    #expect(query.resolve(among: [searchField, find]) { $0 == find ? box(190, 150) : box(100, 100) } == nil)
}
