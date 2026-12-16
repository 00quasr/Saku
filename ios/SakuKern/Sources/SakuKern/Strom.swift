import Foundation

/// Ein Ereignis eines Stroms (Server-Sent Events): `event:` als Name, die `data:`-Zeilen mit Zeilenumbruch verbunden.
struct StromEreignis: Equatable, Sendable {
    let name: String
    let daten: String
}

/// Liest Server-Sent Events Byte für Byte, wie sie ankommen: `event:` und `data:` (auch über mehrere Zeilen), eine
/// Leerzeile schließt das Ereignis ab. Kommentare (`:`) und andere Felder (`id`, `retry`) fallen weg.
struct StromLeser {
    private var zeile: [UInt8] = []
    private var name = "message"
    private var daten: [String] = []

    /// Das nächste Byte; liefert das Ereignis, sobald seine Leerzeile da ist.
    mutating func lies(_ byte: UInt8) -> StromEreignis? {
        guard byte == UInt8(ascii: "\n") else {
            zeile.append(byte)
            return nil
        }
        // der Server schreibt \n; hängt ein Proxy \r davor, gehört es nicht zur Zeile
        if zeile.last == UInt8(ascii: "\r") { zeile.removeLast() }
        let text = String(decoding: zeile, as: UTF8.self)
        zeile.removeAll(keepingCapacity: true)
        if text.isEmpty {
            defer { (name, daten) = ("message", []) }
            return daten.isEmpty ? nil : StromEreignis(name: name, daten: daten.joined(separator: "\n"))
        }
        let teile = text.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        var wert = teile.count > 1 ? teile[1] : ""
        if wert.hasPrefix(" ") { wert = wert.dropFirst() }  // nur das eine Leerzeichen nach dem Doppelpunkt, Einrückung bleibt
        switch teile[0] {
        case "event": name = String(wert)
        case "data": daten.append(String(wert))
        default: break
        }
        return nil
    }
}

extension Schnittstelle {
    /// GET /api/<pfad> als Strom von Ereignissen, bis der Server die Verbindung schließt. Wer nicht mehr zuhört (Aufgabe
    /// abgebrochen, Schleife verlassen), schließt sie, und der Server hört auf zu schreiben. Bei einem Fehler-Status
    /// wirft der Strom den Satz des Servers wie `hole`.
    func strom(_ pfad: String) -> AsyncThrowingStream<StromEreignis, Error> {
        var anfrage = URLRequest(url: adresse(pfad))
        anfrage.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        // vor dem ersten Wort sucht Sensei Aufgaben zur Frage; so lange darf die Leitung still sein
        anfrage.timeoutInterval = 120
        return AsyncThrowingStream { fortsetzung in
            let aufgabe = Task { [sitzung, anfrage] in
                do {
                    let (bytes, antwort) = try await sitzung.bytes(for: anfrage)
                    let status = (antwort as? HTTPURLResponse)?.statusCode ?? 0
                    if !(200..<300).contains(status) {
                        var rumpf = Data()
                        for try await byte in bytes { rumpf.append(byte) }
                        let _: FehlerAntwort = try Schnittstelle.lies(rumpf, status: status)  // wirft den Satz des Servers
                    }
                    // nicht `bytes.lines`: das überspringt die Leerzeilen, an denen ein Ereignis endet
                    var leser = StromLeser()
                    for try await byte in bytes {
                        if let ereignis = leser.lies(byte) { fortsetzung.yield(ereignis) }
                    }
                    fortsetzung.finish()
                } catch {
                    fortsetzung.finish(throwing: error)
                }
            }
            fortsetzung.onTermination = { _ in aufgabe.cancel() }
        }
    }
}
