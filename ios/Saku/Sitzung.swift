import SwiftUI
import WebKit

/// Verbindung zum Saku-Server: Adresse, Anmeldung und die Aufrufe der Schnittstelle für alle Bereiche.
/// In Ansichten: `@Environment(Sitzung.self) private var sitzung`, dann `try await sitzung.hole("heute")`.
@MainActor @Observable
final class Sitzung {
    enum Zustand { case pruefen, abgemeldet, angemeldet }

    private(set) var zustand = Zustand.pruefen
    private(set) var stand: ServerStand?
    private(set) var api: Schnittstelle?
    /// Adresse, wie sie eingegeben wurde; bleibt über den Neustart erhalten.
    var adresse = UserDefaults.standard.string(forKey: "server") ?? ""
    /// Warum die App beim Start nicht verbinden konnte, für die Anmeldung.
    private(set) var meldung: String?

    var server: URL? { api?.server }
    var senseiBereit: Bool { stand?.sensei ?? false }

    /// Hell, dunkel oder wie das Gerät (nil), nach der Einstellung in Saku; ohne Verbindung dunkel wie Saku selbst.
    var farbschema: ColorScheme? {
        switch stand?.farbschema {
        case "hell": .light
        case "system": nil
        default: .dark
        }
    }

    /// Beim Start: mit der gemerkten Adresse verbinden; gilt die Sitzung noch, geht es gleich weiter.
    func starten() async {
        guard !adresse.isEmpty else { zustand = .abgemeldet; return }
        do { try await verbinden() } catch {
            meldung = fehlertext(error)
            zustand = .abgemeldet
        }
    }

    /// Adresse prüfen und sehen, ob der Server ein Passwort will und ob die Sitzung gilt.
    func verbinden() async throws {
        guard let url = Schnittstelle.serverAdresse(adresse) else { throw SakuFehler(status: 0, meldung: "Das ist keine gültige Adresse.") }
        let api = Schnittstelle(server: url)
        let stand: ServerStand = try await api.hole("server")
        guard stand.name == "Saku" else { throw SakuFehler(status: 0, meldung: "Unter dieser Adresse läuft kein Saku.") }
        UserDefaults.standard.set(adresse, forKey: "server")
        self.api = api
        self.stand = stand
        meldung = nil
        if stand.angemeldet { await cookiesTeilen() }
        zustand = stand.angemeldet ? .angemeldet : .abgemeldet
    }

    /// Verbinden und, wenn der Server eins will, mit dem Passwort anmelden.
    func anmelden(passwort: String) async throws {
        try await verbinden()
        guard zustand != .angemeldet, let api else { return }
        let _: Angemeldet = try await api.sende("anmelden", ["passwort": passwort])
        try await verbinden()
    }

    func abmelden() async {
        let _: Angemeldet? = try? await api?.sende("abmelden")
        zustand = .abgemeldet
    }

    /// Nach einer Änderung der Einstellungen (z. B. Farbschema) den Stand des Servers neu lesen.
    func auffrischen() async {
        if let neu: ServerStand = try? await hole("server") { stand = neu }
    }

    // MARK: Aufrufe für die Bereiche (docs/API.md); kennt der Server die Sitzung nicht mehr, erscheint die Anmeldung

    func hole<T: Decodable & Sendable>(_ pfad: String, _ parameter: [String: String?] = [:]) async throws -> T {
        try await aufruf { try await $0.hole(pfad, parameter) }
    }

    func hole<T: Decodable & Sendable>(_ pfad: String, abfrage: [URLQueryItem]) async throws -> T {
        try await aufruf { try await $0.hole(pfad, abfrage: abfrage) }
    }

    func sende<T: Decodable & Sendable>(_ pfad: String, _ rumpf: some Encodable & Sendable) async throws -> T {
        try await aufruf { try await $0.sende(pfad, rumpf) }
    }

    func sende<T: Decodable & Sendable>(_ pfad: String) async throws -> T {
        try await aufruf { try await $0.sende(pfad) }
    }

    private func aufruf<T: Sendable>(_ arbeit: (Schnittstelle) async throws -> T) async throws -> T {
        guard let api else { throw SakuFehler(status: 401, meldung: "Nicht angemeldet.") }
        do { return try await arbeit(api) } catch let fehler as SakuFehler where fehler.status == 401 {
            zustand = .abgemeldet
            throw fehler
        }
    }

    /// Die InhaltAnsicht (WKWebView) lädt Bilder vom Server und braucht dafür dasselbe Sitzungs-Cookie wie die Schnittstelle.
    private func cookiesTeilen() async {
        guard let server else { return }
        for cookie in HTTPCookieStorage.shared.cookies(for: server) ?? [] {
            await WKWebsiteDataStore.default().httpCookieStore.setCookie(cookie)
        }
    }
}
