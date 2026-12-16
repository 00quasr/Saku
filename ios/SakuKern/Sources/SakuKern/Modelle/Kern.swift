import Foundation

/// GET /api/server: frei ohne Anmeldung; `sensei` und `farbschema` erst, wenn angemeldet.
struct ServerStand: Decodable, Equatable {
    let name: String
    let api: Int
    let passwort: Bool
    let angemeldet: Bool
    let sensei: Bool?
    let farbschema: String?
}

/// POST /api/anmelden und /api/abmelden.
struct Angemeldet: Decodable, Equatable {
    let angemeldet: Bool
}

struct FehlerAntwort: Decodable {
    let fehler: String
}
