import SwiftUI

struct Wurzel: View {
    enum Schirm: Equatable { case start, kamera, notiz, ergebnis, handy }
    @EnvironmentObject private var z: Zustand
    @State private var schirm: Schirm = .start
    @State private var bild: UIImage?
    @State private var aufgenommen = Date()
    @State private var letztes: Foto?

    var body: some View {
        VStack(spacing: 0) {
            if z.kopplung == nil || z.geloest {
                KoppelAnsicht()
            } else {
                NetzBand()
                switch schirm {
                case .start: StartAnsicht(schirm: $schirm)
                case .kamera: KameraAnsicht(zurueck: { schirm = .start }) { b in bild = b; aufgenommen = Date(); schirm = .notiz }
                case .notiz:
                    if let bild { NotizAnsicht(bild: bild, aufgenommen: aufgenommen, neu: { schirm = .kamera }, zurueck: { schirm = .start }) { f in letztes = f; self.bild = nil; schirm = .ergebnis } }
                case .ergebnis: if let letztes { ErgebnisAnsicht(ref: letztes.ref, noch: { schirm = .kamera }, fertig: { schirm = .start }) }
                case .handy: HandyAnsicht { schirm = .start }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Farbe.hintergrund.ignoresSafeArea())
        .foregroundStyle(Farbe.text)
        .overlay(alignment: .bottom) {
            if let m = z.meldung {
                Text(m).font(.subheadline.weight(.medium)).padding(.horizontal, 18).padding(.vertical, 11)
                    .foregroundStyle(Farbe.hintergrund).background(Farbe.text, in: Capsule()).padding(.bottom, 62).padding(.horizontal, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: m) { try? await Task.sleep(nanoseconds: 5_000_000_000); z.meldung = nil }
            }
        }
        .animation(.easeOut(duration: 0.2), value: z.meldung)
        .onChange(of: z.geloest) { _, g in if g { schirm = .start } }
    }
}

struct NetzBand: View {
    @EnvironmentObject private var z: Zustand
    var body: some View {
        let n = z.wartend.count
        if z.ohneNetz || z.stoerung != nil {
            Label(z.stoerung ?? "Kein Netz · \(n == 0 ? "nichts wartet" : n == 1 ? "1 Foto wartet" : "\(n) Fotos warten")", systemImage: z.stoerung == nil ? "wifi.slash" : "exclamationmark.triangle")
                .font(.subheadline.weight(.medium)).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16).padding(.vertical, 9)
                .foregroundStyle(Farbe.gelbText).background(Farbe.gelbGrund)
                .accessibilityIdentifier("netzband")
        }
    }
}

struct Kopf: View {
    @EnvironmentObject private var z: Zustand
    let titel: String
    var zurueck: (() -> Void)?
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let zurueck {
                Button(action: zurueck) { Label("KAI an Bord", systemImage: "chevron.left").font(.body.weight(.medium)).foregroundStyle(Farbe.primaer).frame(minHeight: 40) }.accessibilityIdentifier("zurueck")
            } else {
                Text("KAI an Bord").font(.subheadline).foregroundStyle(Farbe.textLeise)
            }
            Text(titel).font(.title.weight(.bold))
            if let s = z.kopplung?.schiff {
                Text([zurueck == nil ? nil : s.name, s.reg, z.anBord.isEmpty ? nil : z.anBord].compactMap { $0 }.joined(separator: " · "))
                    .font(.subheadline).foregroundStyle(Farbe.textLeise)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 14)
        .background(Farbe.flaeche)
        .overlay(alignment: .bottom) { Rectangle().fill(Farbe.rand).frame(height: 1) }
    }
}

struct StartAnsicht: View {
    @EnvironmentObject private var z: Zustand
    @Binding var schirm: Wurzel.Schirm
    @State private var offen: Foto?

    var body: some View {
        Kopf(titel: z.kopplung?.schiff.name ?? "")
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Button { schirm = .kamera } label: {
                    HStack(spacing: 18) {
                        Image(systemName: "camera").font(.system(size: 40)).foregroundStyle(Farbe.primaer)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Foto").font(.title2.weight(.bold))
                            Text("Aufnehmen, Notiz dazu, senden").font(.subheadline).foregroundStyle(Farbe.textLeise)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(22).frame(minHeight: 124).background(Farbe.flaeche)
                    .overlay(alignment: .leading) { Rectangle().fill(Farbe.primaer).frame(width: 6) }
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Farbe.rand))
                }
                .buttonStyle(.plain).accessibilityIdentifier("foto")
                if !z.fremd.isEmpty { Hinweis(symbol: "exclamationmark.triangle", text: "\(z.fremd.count == 1 ? "1 Foto" : "\(z.fremd.count) Fotos") von einem früher gekoppelten Schiff. Sie werden nicht an dieses Schiff gesendet.") }
                Text("Zuletzt gesendet").font(.subheadline.weight(.semibold)).foregroundStyle(Farbe.textLeise)
                if z.fotos.isEmpty { Text("Noch kein Foto.").foregroundStyle(Farbe.textLeise) }
                VStack(spacing: 0) {
                    ForEach(z.fotos) { f in
                        Button { offen = f } label: { FotoZeile(f: f) }.buttonStyle(.plain)
                        if f.id != z.fotos.last?.id { Divider().overlay(Farbe.rand) }
                    }
                }
            }
            .padding(16)
        }
        Button { schirm = .handy } label: { Label("Ohne Anmeldung · Handy des Schiffs", systemImage: "iphone").font(.footnote).foregroundStyle(Farbe.textLeise).frame(maxWidth: .infinity, minHeight: 44) }
            .accessibilityIdentifier("handy")
            .sheet(item: $offen) { f in FotoBlatt(f: f).presentationDetents([.large]) }
    }
}

struct FotoZeile: View {
    @EnvironmentObject private var z: Zustand
    let f: Foto
    var body: some View {
        HStack(spacing: 12) {
            KleinesBild(f: f).frame(width: 60, height: 46).clipShape(RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 2) {
                Text(f.notiz.isEmpty ? "ohne Notiz" : f.notiz).lineLimit(2).multilineTextAlignment(.leading)
                Text(Zeit.kurz(f.aufgenommen)).font(.footnote).foregroundStyle(Farbe.textLeise)
            }
            Spacer(minLength: 8)
            StatusSchild(f: f)
        }
        .padding(.vertical, 9).contentShape(Rectangle())
    }
}

struct StatusSchild: View {
    let f: Foto
    var body: some View {
        switch f.status {
        case .wartet: Schild(text: "wartet", vorne: Farbe.gelbText, hinten: Farbe.gelbGrund)
        case .gesendet: Schild(text: "gesendet", vorne: Farbe.gruenText, hinten: Farbe.gruenGrund)
        case .abgelehnt: Schild(text: "nicht angenommen", vorne: Farbe.rotText, hinten: Farbe.rotGrund)
        }
    }
}

struct KleinesBild: View {
    @EnvironmentObject private var z: Zustand
    let f: Foto
    var body: some View {
        if let b = z.ablage.klein(f) { Color.clear.overlay(Image(uiImage: b).resizable().scaledToFill()).clipped() } else { Farbe.sucher }
    }
}

/// Ein Foto der Liste groß: wohin es ging bzw. warum es noch wartet.
struct FotoBlatt: View {
    @EnvironmentObject private var z: Zustand
    @Environment(\.dismiss) private var zu
    let f: Foto
    @State private var fragen = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack { StatusSchild(f: f); Spacer(); Button("Schließen") { zu() }.foregroundStyle(Farbe.primaer).frame(minHeight: 44) }
                if let b = z.ablage.klein(f) { Image(uiImage: b).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 420).clipShape(RoundedRectangle(cornerRadius: 10)) }
                Text(f.notiz.isEmpty ? "ohne Notiz" : f.notiz).font(.title3.weight(.semibold))
                zeile("Aufgenommen", Zeit.kurz(f.aufgenommen))
                if let g = f.gesendetAt { zeile(f.nachgesendet ? "Nachgesendet" : "Gesendet", Zeit.kurz(g)) }
                if let k = f.korb { zeile("Liegt in", k.hasPrefix("Korb") ? k : "Korb von \(k)") }
                zeile("Schiff", f.schiffName)
                if f.status == .abgelehnt, let g = f.grund { Hinweis(symbol: "exclamationmark.triangle", text: g, rot: true) }
                if f.status != .gesendet { Button("Vom Handy entfernen") { fragen = true }.buttonStyle(NebenKnopf(rot: true)) }
            }
            .padding(18)
        }
        .background(Farbe.hintergrund.ignoresSafeArea()).foregroundStyle(Farbe.text)
        .confirmationDialog("Dieses Foto ist noch nicht in KAI. Wirklich entfernen?", isPresented: $fragen, titleVisibility: .visible) {
            Button("Entfernen", role: .destructive) { z.entfernen(f); zu() }
            Button("Behalten", role: .cancel) {}
        }
    }
    private func zeile(_ a: String, _ b: String) -> some View {
        HStack(alignment: .top) { Text(a).foregroundStyle(Farbe.textLeise); Spacer(); Text(b).multilineTextAlignment(.trailing) }.font(.subheadline)
    }
}

struct KameraAnsicht: View {
    let zurueck: () -> Void
    let fertig: (UIImage) -> Void
    @StateObject private var kamera = Kamera()
    @State private var loest = false
    @State private var fehler = false

    var body: some View {
        Kopf(titel: "Foto", zurueck: zurueck)
        VStack(spacing: 18) {
            ZStack {
                Farbe.sucher
                if Vorfuehrung.an { Color.clear.overlay(Image(uiImage: Vorfuehrung.bild()).resizable().scaledToFill()).clipped() }
                else if kamera.lage == .bereit { KameraVorschau(sitzung: kamera.sitzung) }
                else if kamera.lage == .startet { ProgressView().tint(Farbe.sucherLinie) }
                else { gesperrt }
                Ecken().stroke(Farbe.sucherLinie, lineWidth: 3).padding(16).opacity(0.85).allowsHitTesting(false)
            }
            .aspectRatio(3 / 4, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 16)).frame(maxHeight: .infinity)
            Button { Task { await ausloesen() } } label: {
                Circle().fill(Farbe.primaer).padding(9).background(Circle().fill(Farbe.flaeche)).overlay(Circle().stroke(Farbe.randStark, lineWidth: 5)).frame(width: 80, height: 80)
            }
            .disabled(loest || !(Vorfuehrung.an || kamera.lage == .bereit)).accessibilityLabel("Foto aufnehmen").accessibilityIdentifier("ausloesen")
            Text(fehler ? "Das hat nicht geklappt. Bitte noch einmal." : "Das Foto landet nicht in der Fotos-Mediathek.").font(.footnote).foregroundStyle(fehler ? Farbe.rotText : Farbe.textLeise)
        }
        .padding(16)
        .task { if !Vorfuehrung.an { await kamera.starten() } }
        .onDisappear { kamera.anhalten() }
    }

    private var gesperrt: some View {
        VStack(spacing: 14) {
            Text(kamera.lage == .gesperrt ? "Die App darf die Kamera nicht benutzen." : "Keine Kamera gefunden.").multilineTextAlignment(.center)
            if kamera.lage == .gesperrt, let u = URL(string: UIApplication.openSettingsURLString) { Link("Einstellungen öffnen", destination: u).font(.body.weight(.semibold)) }
        }
        .foregroundStyle(.white).padding(24)
    }

    private func ausloesen() async {
        loest = true; fehler = false
        defer { loest = false }
        if Vorfuehrung.an { let b = Vorfuehrung.bild(); Vorfuehrung.weiter(); fertig(b); return }
        if let b = await kamera.ausloesen() { fertig(b) } else { fehler = true }
    }
}

struct Ecken: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(); let l: CGFloat = 28
        for (x, y, dx, dy) in [(r.minX, r.minY, l, l), (r.maxX, r.minY, -l, l), (r.minX, r.maxY, l, -l), (r.maxX, r.maxY, -l, -l)] {
            p.move(to: CGPoint(x: x + dx, y: y)); p.addLine(to: CGPoint(x: x, y: y)); p.addLine(to: CGPoint(x: x, y: y + dy))
        }
        return p
    }
}

struct NotizAnsicht: View {
    @EnvironmentObject private var z: Zustand
    let bild: UIImage
    let aufgenommen: Date
    let neu: () -> Void
    let zurueck: () -> Void
    let fertig: (Foto) -> Void
    @State private var notiz = ""
    @State private var laeuft = false
    @State private var fehler: String?
    @State private var verwerfen = false
    @FocusState private var tippt: Bool

    var body: some View {
        Kopf(titel: "Foto senden") { verwerfen = true }
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Color.clear.aspectRatio(4 / 3, contentMode: .fit).overlay(Image(uiImage: bild).resizable().scaledToFill()).clipShape(RoundedRectangle(cornerRadius: 14))
                Text("Aufgenommen \(Zeit.voll(aufgenommen))").font(.subheadline).foregroundStyle(Farbe.textLeise)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Notiz (freiwillig)").font(.subheadline).foregroundStyle(Farbe.textLeise)
                        Spacer()
                        if tippt { Button("Fertig") { tippt = false }.font(.body.weight(.semibold)).foregroundStyle(Farbe.primaer).accessibilityIdentifier("notizfertig") }
                    }
                    .frame(minHeight: 30)
                    TextField("Was ist zu sehen?", text: $notiz, axis: .vertical).lineLimit(3...6).focused($tippt).padding(12)
                        .background(Farbe.flaeche, in: RoundedRectangle(cornerRadius: 8)).overlay(RoundedRectangle(cornerRadius: 8).stroke(tippt ? Farbe.primaer : Farbe.randStark))
                        .accessibilityIdentifier("notiz")
                }
                if let fehler { Hinweis(symbol: "exclamationmark.triangle", text: fehler, rot: true) }
                HStack(spacing: 10) {
                    Button("Neu aufnehmen", action: neu).buttonStyle(NebenKnopf()).disabled(laeuft)
                    Button { Task { await senden() } } label: { if laeuft { ProgressView().tint(Farbe.aufPrimaer) } else { Label("Senden", systemImage: "paperplane") } }
                        .buttonStyle(HauptKnopf()).disabled(laeuft).accessibilityIdentifier("senden")
                }
                Text("Geht an: \(z.gehtAn)").font(.subheadline).foregroundStyle(Farbe.textLeise)
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .confirmationDialog("Das Foto ist noch nicht gesendet.", isPresented: $verwerfen, titleVisibility: .visible) {
            Button("Foto verwerfen", role: .destructive, action: zurueck)
            Button("Weiter bearbeiten", role: .cancel) {}
        }
    }

    private func senden() async {
        tippt = false; laeuft = true; fehler = nil
        defer { laeuft = false }
        guard let d = Bild.jpeg(bild, kante: 2400, guete: 0.8) else { fehler = "Das Foto ließ sich nicht verarbeiten."; return }
        do { fertig(try await z.aufnehmen(bild: d, notiz: notiz, aufgenommen: aufgenommen)) }
        catch let e as DienstFehler { fehler = e.text }
        catch { fehler = "Das Foto ließ sich nicht speichern. Ist noch Platz auf dem Handy?" }
    }
}

struct ErgebnisAnsicht: View {
    @EnvironmentObject private var z: Zustand
    let ref: String
    let noch: () -> Void
    let fertig: () -> Void
    var body: some View {
        let f = z.fotos.first { $0.ref == ref }
        Kopf(titel: "Foto", zurueck: fertig)
        VStack(spacing: 14) {
            Spacer()
            switch f?.status {
            case .gesendet:
                Image(systemName: "checkmark.circle.fill").font(.system(size: 66)).foregroundStyle(Farbe.primaer)
                Text(f?.nachgesendet == true ? "Nachgesendet" : "Gesendet").font(.title.weight(.bold))
                if let k = f?.korb { Text("Liegt im \(k.hasPrefix("Korb") ? k : "Korb von \(k)").") }
                if let g = f?.grund { Text(g).font(.footnote).foregroundStyle(Farbe.textLeise) }
            case .abgelehnt:
                Image(systemName: "exclamationmark.triangle").font(.system(size: 60)).foregroundStyle(Farbe.rotText)
                Text("Nicht angenommen").font(.title.weight(.bold))
                Text(f?.grund ?? "")
            default:
                Image(systemName: "clock.arrow.circlepath").font(.system(size: 60)).foregroundStyle(Farbe.gelbText)
                Text("Gespeichert").font(.title.weight(.bold))
                Text("\(z.stoerung == nil ? "Kein Netz." : "KAI nimmt gerade nichts an.") Das Foto wird nachgesendet, sobald es wieder geht. Die Aufnahmezeit \(f.map { Zeit.voll($0.aufgenommen) } ?? "") bleibt erhalten.").foregroundStyle(Farbe.textLeise)
            }
            Spacer()
            Button(action: noch) { Label("Noch ein Foto", systemImage: "camera") }.buttonStyle(HauptKnopf()).accessibilityIdentifier("noch")
            Button("Fertig", action: fertig).buttonStyle(NebenKnopf()).accessibilityIdentifier("fertig")
        }
        .multilineTextAlignment(.center).padding(20)
    }
}

struct KoppelAnsicht: View {
    @EnvironmentObject private var z: Zustand
    @State private var adresse = Bundle.main.object(forInfoDictionaryKey: "KAIAdresse") as? String ?? ""
    @State private var code = ""
    @State private var laeuft = false
    @State private var fehler: String?
    @FocusState private var feld: Int?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("KAI an Bord").font(.subheadline).foregroundStyle(Farbe.textLeise)
                Text(z.geloest ? "Kopplung gelöst" : "Handy koppeln").font(.largeTitle.weight(.bold))
                if z.geloest {
                    Hinweis(symbol: "link", text: "In KAI wurde die Kopplung mit \(z.kopplung?.schiff.name ?? "dem Schiff") gelöst.\(z.wartend.isEmpty ? "" : " \(z.wartend.count == 1 ? "1 Foto wartet" : "\(z.wartend.count) Fotos warten") noch auf diesem Handy und geht erst hinaus, wenn es wieder mit demselben Schiff gekoppelt ist.")", rot: true)
                }
                Text("Das Büro erzeugt in KAI einen Code für das Schiff. Er gilt 30 Minuten und nur einmal. Danach braucht das Handy keine Anmeldung.").foregroundStyle(Farbe.textLeise)
                eingabe("Adresse von KAI", "https://kai.beispiel.de", $adresse, 1).keyboardType(.URL).textInputAutocapitalization(.never).textContentType(.URL).submitLabel(.next).onSubmit { feld = 2 }
                eingabe("Kopplungscode", "XXXX-XXXX", $code, 2).textInputAutocapitalization(.characters).font(.title2.monospaced().weight(.medium)).submitLabel(.done).onSubmit { Task { await koppeln() } }
                    // Erst den vollständigen Code in Form bringen: ein Umschreiben mitten im Tippen verschluckt Zeichen
                    .onChange(of: code) { _, n in fehler = nil; let s = Dienst.code(n); if s.count == 9, s != n { code = s } }
                if let fehler { Hinweis(symbol: "exclamationmark.triangle", text: fehler, rot: true).accessibilityIdentifier("koppelfehler") }
                Button { Task { await koppeln() } } label: { if laeuft { ProgressView().tint(Farbe.aufPrimaer) } else { Text("Koppeln") } }
                    .buttonStyle(HauptKnopf()).disabled(laeuft || adresse.isEmpty || Dienst.code(code).count < 9).accessibilityIdentifier("koppeln")
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear { if let a = z.kopplung?.adresse { adresse = a } }
    }

    private func eingabe(_ titel: String, _ platz: String, _ wert: Binding<String>, _ nr: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(titel).font(.subheadline).foregroundStyle(Farbe.textLeise)
            TextField(platz, text: wert).focused($feld, equals: nr).autocorrectionDisabled().padding(13)
                .background(Farbe.flaeche, in: RoundedRectangle(cornerRadius: 8)).overlay(RoundedRectangle(cornerRadius: 8).stroke(feld == nr ? Farbe.primaer : Farbe.randStark))
                .accessibilityIdentifier(nr == 1 ? "adresse" : "code")
        }
    }

    private func koppeln() async {
        guard !laeuft else { return }
        feld = nil; laeuft = true; fehler = nil
        defer { laeuft = false }
        do { try await z.koppeln(adresse: adresse, code: code) } catch let e as DienstFehler { fehler = e.text } catch { fehler = "Das hat nicht geklappt." }
    }
}

struct HandyAnsicht: View {
    @EnvironmentObject private var z: Zustand
    let zurueck: () -> Void
    @State private var fragen = false
    var body: some View {
        Kopf(titel: "Dieses Handy", zurueck: zurueck)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                zeile("Schiff", z.kopplung?.schiff.name ?? "")
                zeile("KAI", z.kopplung?.adresse.replacingOccurrences(of: "https://", with: "") ?? "")
                zeile("Zuletzt verbunden", z.verbundenAt.map(Zeit.kurz) ?? "noch nicht")
                zeile("Fotos warten", String(z.wartend.count))
                zeile("App-Fassung", z.dienst.version)
                Text("Die Kopplung löst normalerweise das Büro in KAI. Hier nur, wenn das Handy an ein anderes Schiff geht.").font(.footnote).foregroundStyle(Farbe.textLeise).padding(.vertical, 16)
                Button("Neu koppeln") { fragen = true }.buttonStyle(NebenKnopf(rot: true)).accessibilityIdentifier("neukoppeln")
            }
            .padding(16)
        }
        .confirmationDialog(z.wartend.isEmpty ? "Danach braucht das Handy einen neuen Code aus KAI." : "\(z.wartend.count == 1 ? "1 Foto ist" : "\(z.wartend.count) Fotos sind") noch nicht gesendet. Danach braucht das Handy einen neuen Code aus KAI.", isPresented: $fragen, titleVisibility: .visible) {
            Button("Kopplung vergessen", role: .destructive) { z.vergessen() }
            Button("Abbrechen", role: .cancel) {}
        }
    }
    private func zeile(_ a: String, _ b: String) -> some View {
        VStack(spacing: 0) { HStack { Text(a).foregroundStyle(Farbe.textLeise); Spacer(); Text(b).multilineTextAlignment(.trailing) }.padding(.vertical, 13); Divider().overlay(Farbe.rand) }
    }
}
