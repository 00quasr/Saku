import Foundation

/// Fehler der Schnittstelle: der Satz des Servers (`{"fehler": …}`) mit dem HTTP-Status.
struct SakuFehler: LocalizedError, Equatable {
    let status: Int
    let meldung: String
    var errorDescription: String? { meldung }
}

/// JSON-Schnittstelle des Saku-Servers (docs/API.md). Schlüssel kommen in snake_case und heißen in Swift camelCase.
final class Schnittstelle: @unchecked Sendable {
    let server: URL
    let sitzung: URLSession  // auch für Erweiterungen in anderen Dateien (Strom für Sensei)

    init(server: URL, sitzung: URLSession = .shared) {
        self.server = server
        self.sitzung = sitzung
    }

    static let leser: JSONDecoder = {
        let leser = JSONDecoder()
        leser.keyDecodingStrategy = .convertFromSnakeCase
        return leser
    }()

    static let schreiber: JSONEncoder = {
        let schreiber = JSONEncoder()
        schreiber.keyEncodingStrategy = .convertToSnakeCase
        return schreiber
    }()

    /// Adresse aus der Eingabe: ohne Schema https, nur für diesen Rechner und das Heimnetz http.
    static func serverAdresse(_ eingabe: String) -> URL? {
        var text = eingabe.trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasSuffix("/") { text.removeLast() }
        if !text.contains("://") {
            let host = text.split(separator: ":").first.map(String.init) ?? ""
            let lokal = host == "localhost" || host.hasSuffix(".local") || host.split(separator: ".").allSatisfy { Int($0) != nil }
            text = (lokal ? "http://" : "https://") + text
        }
        guard let url = URL(string: text), let host = url.host, !host.isEmpty, ["http", "https"].contains(url.scheme) else { return nil }
        return url
    }

    func adresse(_ pfad: String, _ parameter: [String: String?] = [:]) -> URL {
        adresse(pfad, abfrage: parameter.compactMap { name, wert in wert.map { URLQueryItem(name: name, value: $0) } }.sorted { $0.name < $1.name })
    }

    func adresse(_ pfad: String, abfrage: [URLQueryItem]) -> URL {
        var teile = URLComponents(url: server.appendingPathComponent("api/" + pfad), resolvingAgainstBaseURL: false)!
        if !abfrage.isEmpty { teile.queryItems = abfrage }
        return teile.url!
    }

    /// GET /api/<pfad>; Parameter mit nil fallen weg.
    func hole<T: Decodable>(_ pfad: String, _ parameter: [String: String?] = [:]) async throws -> T {
        try await anfrage("GET", adresse(pfad, parameter), rumpf: nil)
    }

    /// GET /api/<pfad> mit einer Abfrage, die Namen mehrfach nennen darf (`Ziel.abfrage`).
    func hole<T: Decodable>(_ pfad: String, abfrage: [URLQueryItem]) async throws -> T {
        try await anfrage("GET", adresse(pfad, abfrage: abfrage), rumpf: nil)
    }

    /// POST /api/<pfad> mit JSON-Rumpf.
    func sende<T: Decodable>(_ pfad: String, _ rumpf: some Encodable) async throws -> T {
        try await anfrage("POST", adresse(pfad), rumpf: Self.schreiber.encode(rumpf))
    }

    /// POST /api/<pfad> ohne Rumpf.
    func sende<T: Decodable>(_ pfad: String) async throws -> T {
        try await anfrage("POST", adresse(pfad), rumpf: nil)
    }

    private func anfrage<T: Decodable>(_ methode: String, _ url: URL, rumpf: Data?) async throws -> T {
        var anfrage = URLRequest(url: url)
        anfrage.httpMethod = methode
        anfrage.setValue("application/json", forHTTPHeaderField: "Accept")
        if let rumpf {
            anfrage.httpBody = rumpf
            anfrage.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (daten, antwort) = try await sitzung.data(for: anfrage)
        return try Self.lies(daten, status: (antwort as? HTTPURLResponse)?.statusCode ?? 0)
    }

    /// Antwort lesen; bei einem Fehler-Status den Satz des Servers werfen.
    static func lies<T: Decodable>(_ daten: Data, status: Int = 200) throws -> T {
        guard (200..<300).contains(status) else {
            let satz = (try? leser.decode(FehlerAntwort.self, from: daten))?.fehler
            throw SakuFehler(status: status, meldung: satz ?? "Der Server antwortet nicht wie erwartet (Status \(status)).")
        }
        return try leser.decode(T.self, from: daten)
    }
}
