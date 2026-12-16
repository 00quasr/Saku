import Foundation
import XCTest
@testable import SakuKern

/// Beispielantwort des Servers als Modell lesen: Beispiele/<name>.json, geschrieben von pytest (tests/api_hilfe.py).
func beispiel<T: Decodable>(_ name: String, als typ: T.Type = T.self) throws -> T {
    let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Beispiele"), "Beispiele/\(name).json fehlt")
    return try Schnittstelle.lies(Data(contentsOf: url))
}
