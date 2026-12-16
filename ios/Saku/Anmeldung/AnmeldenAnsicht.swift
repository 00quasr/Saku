import SwiftUI

/// Adresse des Saku-Servers und, wenn er eins verlangt, das Passwort.
struct AnmeldenAnsicht: View {
    @Environment(Sitzung.self) private var sitzung
    @State private var passwort = ""
    @State private var fehler: String?
    @State private var laeuft = false

    var body: some View {
        @Bindable var sitzung = sitzung
        NavigationStack {
            Form {
                Section {
                    TextField("saku.example.org", text: $sitzung.adresse)
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Passwort", text: $passwort)
                        .textContentType(.password)
                        .onSubmit(verbinden)
                } header: {
                    Text("Dein Saku-Server")
                } footer: {
                    Text("Die Adresse, unter der Saku im Netz läuft. Das Passwort ist das aus SAKU_PASSWORT; läuft Saku ohne, bleibt das Feld leer.")
                }
                if let text = fehler ?? sitzung.meldung {
                    Section { Text(text).foregroundStyle(Color.beni) }
                }
                Section {
                    Button(action: verbinden) {
                        if laeuft { ProgressView() } else { Text("Verbinden") }
                    }
                    .disabled(laeuft || sitzung.adresse.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .navigationTitle("咲く Saku")
        }
    }

    private func verbinden() {
        laeuft = true
        Task {
            do {
                try await sitzung.anmelden(passwort: passwort)
                fehler = nil
            } catch {
                self.fehler = fehlertext(error)
            }
            laeuft = false
        }
    }
}
