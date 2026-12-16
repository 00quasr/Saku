import SwiftUI

/// Adresse des Saku-Servers und, wenn er eins verlangt, das Passwort.
struct AnmeldenAnsicht: View {
    @Environment(Sitzung.self) private var sitzung
    @State private var passwort = ""
    @State private var fehler: String?
    @State private var laeuft = false
    @FocusState private var fokus: Feld?

    private enum Feld { case adresse, passwort }

    var body: some View {
        GeometryReader { flaeche in
            ScrollView {
                formular(sitzung: sitzung)
                    // in der Mitte, solange Platz ist; mit Tastatur oder großer Schrift scrollt es
                    .frame(minHeight: flaeche.size.height)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .foregroundStyle(Color.sumi)
        .background(Color.washi.ignoresSafeArea())
    }

    private func formular(sitzung: Sitzung) -> some View {
        @Bindable var sitzung = sitzung
        return VStack(alignment: .leading, spacing: 12) {
            logo.frame(maxWidth: .infinity).padding(.bottom, 32)
            SakuEtikett(text: "Dein Saku-Server")
            TextField("saku.example.org", text: $sitzung.adresse)
                .keyboardType(.URL)
                .textContentType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.next)
                .focused($fokus, equals: .adresse)
                .onSubmit { fokus = .passwort }
                .eingabefeld(fokus: fokus == .adresse)
                .accessibilityLabel("Adresse des Servers")
            SecureField("Passwort", text: $passwort)
                .textContentType(.password)
                .submitLabel(.go)
                .focused($fokus, equals: .passwort)
                .onSubmit(verbinden)
                .eingabefeld(fokus: fokus == .passwort)
            Text("Die Adresse, unter der Saku im Netz läuft. Das Passwort ist das aus SAKU_PASSWORT; läuft Saku ohne, bleibt das Feld leer.")
                .kleinGedaempft()
            if let text = fehler ?? sitzung.meldung {
                SakuHinweis(text, art: .fehler).transition(.tusche)
            }
            Button(action: verbinden) {
                Group {
                    if laeuft { ProgressView().tint(Color.sumiMittel) } else { Text("Verbinden") }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(SakuKnopf(gefuellt: true))
            .disabled(laeuft || sitzung.adresse.trimmingCharacters(in: .whitespaces).isEmpty)
            .padding(.top, 12)
        }
        .frame(maxWidth: 420)
        .padding(.horizontal, 24).padding(.vertical, 32)
        .frame(maxWidth: .infinity)
    }

    /// Das Logo der Web-Oberfläche: 咲 in Zinnoberrot, darunter der Name. Das Zeichen ist das Bild des Startbildschirms.
    private var logo: some View {
        VStack(spacing: 12) {
            Image("Start").accessibilityHidden(true)
            Text("Saku").font(.mincho(32, relativeTo: .largeTitle)).accessibilityAddTraits(.isHeader)
            Text("Dein Trainer für die Abschlussprüfung.").font(.subheadline).foregroundStyle(Color.sumiMittel)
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
