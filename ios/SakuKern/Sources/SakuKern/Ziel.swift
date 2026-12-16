import Foundation

/// Die Bereiche der App, in der Reihenfolge der Reiter.
enum Reiter: String, Hashable, CaseIterable, Sendable {
    case heute, ueben, rechnen, pruefung, lernpfad, themen, sensei, einstellungen
}

/// Sprungziel in der App, geschrieben wie die Adresse der Web-Oberfläche: `/keiko/?thema=12`, `/rechnen/subnetz`, `/michi/3`.
/// So kann der Server Verweise mit `url_for` angeben, und Links in Inhalts-Dokumenten führen in den passenden Bereich.
struct Ziel: Equatable, Sendable {
    let reiter: Reiter
    /// Pfad nach dem Bereich: `["subnetz"]`, `["grundwissen"]`, `["3", "test"]`; der Bereich deutet ihn selbst.
    let rest: [String]
    /// Je Name der erste Wert; alle Werte in `abfrage`.
    let parameter: [String: String]
    /// Die Abfrage vollständig und in ihrer Reihenfolge, auch mehrfache Namen (`thema=3&thema=7`): so reicht Üben sie weiter.
    let abfrage: [URLQueryItem]

    /// Erster Teil der Web-Adresse → Bereich; alles andere (Analyse, Bilder, Dateien) gibt es in der App nicht.
    private static let bereiche: [String: Reiter] = [
        "": .heute, "fahrplan": .heute, "keiko": .ueben, "rechnen": .rechnen, "shiken": .pruefung, "michi": .lernpfad,
        "niwa": .themen, "sensei": .sensei, "einstellungen": .einstellungen,
    ]

    init?(pfad: String) {
        guard let teile = URLComponents(string: pfad) else { return nil }
        let stuecke = teile.path.split(separator: "/").map(String.init)
        guard let reiter = Self.bereiche[stuecke.first ?? ""] else { return nil }
        self.reiter = reiter
        // „fahrplan“ gehört zu Heute und bleibt als Rest stehen, sonst fällt der Name des Bereichs weg
        rest = stuecke.first == "fahrplan" ? stuecke : Array(stuecke.dropFirst())
        abfrage = teile.queryItems ?? []
        parameter = Dictionary(abfrage.compactMap { eintrag in eintrag.value.map { (eintrag.name, $0) } }, uniquingKeysWith: { erster, _ in erster })
    }

    /// Link aus einem Inhalts-Dokument: nur Adressen des eigenen Servers sind Ziele.
    init?(url: URL, server: URL?) {
        guard url.host == server?.host, let teile = URLComponents(url: url, resolvingAgainstBaseURL: true) else { return nil }
        self.init(pfad: teile.path + (teile.query.map { "?" + $0 } ?? ""))
    }
}
