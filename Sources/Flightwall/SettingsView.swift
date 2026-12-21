import ApplicationServices
import Observation
import SwiftUI

/// What the setup guide has collected so far. Nothing here is applied until "Bitir"; closing the guide drops it.
@MainActor
@Observable
final class WizardDraft {
    var settings: FlightSettings?
    var placeName = ""
    var placeNameFor = ""
    var launchAtLogin = false
    var mapEnabled = false
    var hideFromSharing = false
    var emergencyAlerts = true
    var photoContact = ""
    var liveLocation = false
}

/// The settings window: one tab per topic.
struct SettingsView: View {
    let state: FlightControlsState
    let actions: FlightActions
    @Bindable var prefs: AppPreferences

    var body: some View {
        TabView {
            Form {
                Section {
                    LocationSection(current: state.snapshot.settings, save: { actions.saveSettings($0) }, addProfile: { name, center in
                        prefs.profiles.append(LocationProfile(name: name, center: center, radius: state.snapshot.settings?.radius ?? 25))
                    })
                } footer: {
                    Text(L("Konum ve yarıçap yakındaki uçakları bulmak için seçtiğin veri kaynağına gönderilir. Yer araması yazdığın metni Apple Haritalar’a gönderir."))
                }
                ProfileSection(current: state.snapshot.settings, prefs: prefs, save: { actions.saveSettings($0) })
            }
            .formStyle(.grouped)
            .tabItem { Label(L("Konum"), systemImage: "location") }

            VStack(spacing: 0) {
            SettingsPreview(snapshot: state.snapshot, shadow: prefs.altitudeShadow)
            Form {
                Toggle(L("Masaüstü katmanı"), isOn: Binding(get: { state.snapshot.overlayEnabled }, set: { actions.setOverlayEnabled($0) }))
                Toggle(L("Uçuş izi"), isOn: Binding(get: { state.snapshot.trailsVisible }, set: { actions.setTrailsVisible($0) }))
                LabeledContent(L("Radar")) {
                    Slider(value: Binding(get: { state.snapshot.radarOpacity }, set: { actions.setRadarOpacity($0) }), in: 0...1)
                        .frame(width: 160)
                }
                LabeledContent(L("Uçaklar")) {
                    Slider(value: Binding(get: { state.snapshot.planeOpacity }, set: { actions.setPlaneOpacity($0) }), in: 0.2...1)
                        .frame(width: 160)
                }
                LabeledContent(L("Uçak boyutu")) {
                    Slider(value: Binding(get: { state.snapshot.markerScale }, set: { actions.setMarkerScale($0) }), in: 0.7...1.8)
                        .frame(width: 160)
                }
                LabeledContent(L("Detay kartı")) {
                    Slider(value: Binding(get: { state.snapshot.cardOpacity }, set: { actions.setCardOpacity($0) }), in: 0.3...1)
                        .frame(width: 160)
                }
                Toggle(L("Harita"), isOn: Binding(get: { state.snapshot.mapEnabled }, set: { actions.setMapEnabled($0) }))
                if state.snapshot.mapEnabled {
                    LabeledContent(L("Harita görünürlüğü")) {
                        Slider(value: Binding(get: { state.snapshot.mapOpacity }, set: { actions.setMapOpacity($0) }), in: 0.05...0.8)
                            .frame(width: 160)
                    }
                }
                Picker(L("Etiket rengi"), selection: Binding(get: { state.snapshot.markerColor }, set: { actions.setMarkerColor($0) })) {
                    Text(L("Havayolu rengi")).tag("airline")
                    Text(L("Beyaz")).tag("white")
                    Text(L("Siyah")).tag("black")
                    Text(L("İrtifaya göre")).tag("altitude")
                }
                Toggle(L("İrtifa gölgesi"), isOn: $prefs.altitudeShadow)
                Toggle(L("Gece solukluğu"), isOn: $prefs.nightDim)
                if prefs.nightDim {
                    LabeledContent(L("Gece miktarı")) {
                        Slider(value: $prefs.nightAmount, in: 0.1...0.8)
                            .frame(width: 160)
                    }
                }
                Toggle(L("Havalimanları ve pistler"), isOn: $prefs.airfields)
                Toggle(L("Varış çizgisi"), isOn: $prefs.arrivalLine)
                Picker(L("İrtifa"), selection: Binding(get: { state.snapshot.minAltitude }, set: { actions.setMinAltitude($0) })) {
                    ForEach(FlightControlsState.altitudeChoices, id: \.self) { value in
                        Text(value == 0 ? L("Tümü") : L("%@ ft üstü", value.formatted())).tag(value)
                    }
                }
                Toggle(L("Tüm ekranlarda"), isOn: Binding(get: { state.snapshot.allScreens }, set: { actions.setAllScreens($0) }))
            }
            .formStyle(.grouped)
            }
            .tabItem { Label(L("Görünüm"), systemImage: "paintpalette") }

            VStack(spacing: 0) {
                CardPreview(options: prefs.card, opacity: state.snapshot.cardOpacity)
                Form {
                    Section {
                        Toggle(L("Havayolu ülkesi bayrağı"), isOn: $prefs.card.flag)
                        Toggle(L("Askeri / helikopter etiketi"), isOn: $prefs.card.badges)
                        Toggle(L("İşletmeci"), isOn: $prefs.card.operatorName)
                        Toggle(L("Uçuş evresi"), isOn: $prefs.card.phase)
                        Toggle(L("Tahmini varış süresi"), isOn: $prefs.card.eta)
                        Toggle(L("Mach"), isOn: $prefs.card.mach)
                        Toggle(L("Gösterge hızı (IAS)"), isOn: $prefs.card.indicatedSpeed)
                        Toggle(L("Hedef irtifa"), isOn: $prefs.card.targetAltitude)
                        Toggle(L("Rüzgâr"), isOn: $prefs.card.wind)
                        Toggle(L("Dış sıcaklık"), isOn: $prefs.card.temperature)
                        Toggle(L("Squawk kodu"), isOn: $prefs.card.squawk)
                    } header: {
                        Text(L("Kartta görünen bilgiler"))
                    } footer: {
                        Text(L("Veri yoksa ilgili satır hiç görünmez."))
                    }
                }
                .formStyle(.grouped)
            }
            .tabItem { Label(L("Kart"), systemImage: "rectangle.on.rectangle") }

            Form {
                if state.snapshot.notificationsDenied { NotificationsDeniedNote() }
                Toggle(L("Acil durum bildirimi"), isOn: Binding(get: { state.snapshot.emergencyAlerts }, set: { actions.setEmergencyAlerts($0) }))
                Toggle(L("Ekran paylaşımında gizle"), isOn: Binding(get: { state.snapshot.hideFromSharing }, set: { actions.setHideFromSharing($0) }))
                Toggle(L("Canlı konum"), isOn: $prefs.liveLocation)
                if prefs.liveLocation && state.snapshot.locationDenied { LocationDeniedNote() }
                WatchSection(prefs: prefs)
                Section {
                    Toggle(L("Uçak defteri"), isOn: $prefs.sightingLog)
                    Toggle(L("Günlük özet"), isOn: $prefs.dailySummary).disabled(!prefs.sightingLog)
                    if prefs.dailySummary {
                        LabeledContent(L("Saat: %d:00", Int(prefs.summaryHour))) {
                            Slider(value: $prefs.summaryHour, in: 0...23, step: 1).frame(width: 160)
                        }
                    }
                    Toggle(L("Son saati tekrar oynat"), isOn: $prefs.replay)
                } header: {
                    Text(L("Eğlence"))
                } footer: {
                    Text(L("Defter yalnız bu Mac’te tutulur. Yeni bir tip ya da havayolu görünce bildirim gelir. Tekrar oynatma bellekte son bir saati tutar."))
                }
                Section {
                    Picker(L("Menü çubuğunda"), selection: $prefs.menuBarMode) {
                        ForEach(MenuBarMode.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    Picker(L("Katmanı aç/kapat"), selection: $prefs.hotkeyLayer) {
                        ForEach(HotkeyChoice.allCases, id: \.self) { Text($0.title(letter: "F")).tag($0) }
                    }
                    Picker(L("En yakın uçağın kartı"), selection: $prefs.hotkeyCard) {
                        ForEach(HotkeyChoice.allCases, id: \.self) { Text($0.title(letter: "N")).tag($0) }
                    }
                } header: {
                    Text(L("Kısayollar"))
                } footer: {
                    Text(L("Kısayol başka bir uygulamayla çakışırsa başka bir birleşim seç."))
                }
            }
            .formStyle(.grouped)
            .tabItem { Label(L("Bildirim"), systemImage: "bell") }

            Form {
                Toggle(L("Girişte aç"), isOn: Binding(get: { state.snapshot.launchAtLogin }, set: { actions.setLaunchAtLogin($0) }))
                Section {
                    TextField(L("E-posta"), text: Binding(get: { state.snapshot.photoContact }, set: { actions.setPhotoContact($0) })).glassField()
                        .textContentType(.emailAddress)
                } header: {
                    Text(L("Planespotters iletişim e-postası"))
                } footer: {
                    Text(L("Uçak fotoğrafları için Planespotters’a istek yapılırken kimlik olarak gönderilir. Boş bırakırsan fotoğraf gösterilmez."))
                }
                Section {
                    Picker(L("Kaynak"), selection: $prefs.dataSource) {
                        ForEach(ADSBClient.Source.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                } header: {
                    Text(L("Uçuş verisi"))
                } footer: {
                    Text(L("Konumun ve yarıçapın seçtiğin kaynağa gönderilir. Kaynaklar açık ADS-B verisi sunar; adsb.lol verisi ODbL lisanslıdır."))
                }
                Button(L("Kurulum sihirbazını yeniden çalıştır")) { actions.runWizard() }
            }
            .formStyle(.grouped)
            .tabItem { Label(L("Genel"), systemImage: "gearshape") }
        }
        .frame(width: 480, height: 560)
    }
}

/// First-run setup: welcome, location, options, done.
struct WizardView: View {
    let state: FlightControlsState
    let actions: FlightActions
    @Bindable var draft: WizardDraft
    @State private var step: Int
    private let lastStep = 4

    init(state: FlightControlsState, actions: FlightActions, draft: WizardDraft, step: Int = 0) {
        self.state = state
        self.actions = actions
        self.draft = draft
        _step = State(initialValue: step)
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch step {
                case 0: welcome
                case 1: location
                case 2: permissions
                case 3: optional
                default: done
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(24)
            Divider()
            HStack {
                ProgressView(value: Double(step), total: Double(lastStep))
                    .frame(width: 80)
                    .accessibilityLabel(L("Adım %d / %d", step + 1, lastStep + 1))
                Spacer()
                if step > 0 {
                    Button(L("Geri")) { step -= 1 }
                        .buttonStyle(.glass)
                }
                if step < lastStep {
                    Button(step == 0 ? L("Başla") : L("Devam"), action: { step += 1 })
                        .buttonStyle(.glassProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(step == 1 && draft.settings == nil)
                } else {
                    Button(L("Bitir")) { actions.finishWizard() }
                        .buttonStyle(.glassProminent)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(14)
        }
        .frame(width: 480, height: 520)
    }

    private func heading(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.title2.weight(.semibold))
            Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 18) {
            Image(systemName: "airplane")
                .font(.system(size: 40))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            heading(L("Flightwall’a hoş geldin"),
                    L("Bulunduğun yerin çevresindeki uçakları masaüstünde, gerçek konumlarında gösterir. Birkaç adımda kuralım."))
        }
    }

    private var location: some View {
        VStack(alignment: .leading, spacing: 14) {
            heading(L("Neredesin?"), L("Konumunu al ya da enlem ve boylamı yaz. Yarıçap, ne kadar uzaktaki uçakların görüneceğini belirler."))
            LocationSection(current: draft.settings, save: { draft.settings = $0 }, draft: draft)
            Text(L("Konum yalnızca “Konumumu Al”a bastığında alınır ve bu Mac’te saklanır. Yakındaki uçakları bulmak için konum ve yarıçap seçtiğin veri kaynağına (adsb.fi, olmazsa adsb.lol) gönderilir."))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if draft.settings != nil {
                Label(L("Konum seçildi"), systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.callout)
            }
        }
    }

    /// One switch with a plain explanation under it.
    private func permission(_ title: String, _ detail: String, offNote: String? = nil, icon: String, isOn: Binding<Bool>) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 26)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Toggle(title, isOn: isOn).fontWeight(.medium)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let offNote, !isOn.wrappedValue {
                    Label(offNote, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 16) {
            heading(L("İzinler"), L("Flightwall yalnızca aşağıdakileri ister. Hepsini sonra Ayarlar’dan değiştirebilirsin."))
            permission(L("Acil durum bildirimi"),
                       L("Yakındaki bir uçak acil durum kodu (7500, 7600, 7700) verirse macOS bildirimi gönderir. Bitir’e basınca macOS bunun için onay ister."),
                       offNote: L("Kapalı: acil durum bildirimi gelmez."),
                       icon: "bell", isOn: $draft.emergencyAlerts)
            if state.snapshot.notificationsDenied { NotificationsDeniedNote() }
            permission(L("Girişte aç"),
                       L("Bilgisayarı açtığında Flightwall kendiliğinden başlar. macOS bunu Ayarlar > Genel > Giriş Öğeleri’nde de gösterir."),
                       offNote: L("Kapalı: Mac’i açınca Flightwall’ı elle başlatman gerekir."),
                       icon: "power", isOn: $draft.launchAtLogin)
            permission(L("Canlı konum"),
                       L("Mac’inin konumunu izler; yer değiştirdikçe uçak alanı seninle taşınır. Açarsan seçtiğin yerin yerini Mac’in konumu alır. macOS onay ister."),
                       offNote: L("Kapalı: konum sabit kalır, değiştirmek için elle seçersin."),
                       icon: "location", isOn: $draft.liveLocation)
            if draft.liveLocation && state.snapshot.locationDenied { LocationDeniedNote() }
            RightClickPermission()
            permission(L("Ekran paylaşımında gizle"),
                       L("Ekran paylaşırken ya da kaydederken uçaklar ve kart karşı tarafa görünmez."),
                       offNote: L("Kapalı: ekran paylaşırken uçaklar ve kart karşı tarafa da görünür."),
                       icon: "rectangle.on.rectangle.slash", isOn: $draft.hideFromSharing)
        }
    }

    private var optional: some View {
        VStack(alignment: .leading, spacing: 16) {
            heading(L("İsteğe bağlı"), L("İkisi de internet kullanır. İstemezsen boş bırak."))
            permission(L("Harita arka planı"),
                       L("Radarın altına silik bir Apple Haritalar görüntüsü koyar. Harita için konumun ve yarıçapın Apple’a gider. Kapalı gelir."),
                       offNote: L("Kapalı: radarın altında harita görünmez."),
                       icon: "map", isOn: $draft.mapEnabled)
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "photo")
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .frame(width: 26)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("Uçak fotoğrafları")).fontWeight(.medium)
                    TextField(L("Planespotters iletişim e-postası (isteğe bağlı)"), text: $draft.photoContact)
                        .glassField()
                    Text(L("Uçak fotoğrafları için Planespotters’a kimlik olarak gönderilir. Boş bırakırsan fotoğraf gösterilmez."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// What the user switched off or did not allow, in plain words, for the last step.
    private var missingFeatures: [String] {
        var lines: [String] = []
        if state.snapshot.notificationsDenied {
            lines.append(L("Bildirimler: macOS izin vermedi; acil durum, izleme listesi, günlük özet ve yeni tip bildirimleri gelmez."))
        } else if !draft.emergencyAlerts {
            lines.append(L("Bildirimler: acil durum bildirimi gelmez."))
        }
        if !AXIsProcessTrusted() { lines.append(L("Sağ tık: uçağın üstünde sağ tık iki kez gerekir (Erişilebilirlik izni yok).")) }
        if draft.photoContact.trimmingCharacters(in: .whitespaces).isEmpty { lines.append(L("Uçak fotoğrafları: e-posta girmediğin için gösterilmez.")) }
        if !draft.mapEnabled { lines.append(L("Harita arka planı kapalı.")) }
        return lines
    }

    private var done: some View {
        VStack(alignment: .leading, spacing: 18) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 40))
                .foregroundStyle(.green)
                .accessibilityHidden(true)
            heading(L("Hazır"), L("Uçaklar birazdan masaüstünde belirecek. Menü çubuğundaki uçak simgesinden ayarlara ulaşabilirsin. Bir uçağa uzun basarsan detay kartı açılır."))
            let missing = missingFeatures
            if !missing.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L("Şunlar şu an çalışmayacak:")).font(.callout.weight(.semibold))
                    ForEach(missing, id: \.self) { line in
                        Label(line, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(L("Hepsini Ayarlar’dan sonra açabilirsin."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}


/// Shown when macOS has refused notifications: says what stops working and where to change it.
struct NotificationsDeniedNote: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(L("macOS bildirimlere izin vermedi. Acil durum, izleme listesi, günlük özet ve yeni tip bildirimleri gelmez."), systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
            Button(L("Bildirim ayarlarını aç")) {
                if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") { NSWorkspace.shared.open(url) }
            }
        }
    }
}

/// Shown when live location is on but macOS has refused the location permission.
struct LocationDeniedNote: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(L("macOS konum iznini vermedi. Canlı konum çalışmaz."), systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
            Button(L("Konum ayarlarını aç")) {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") { NSWorkspace.shared.open(url) }
            }
        }
    }
}

/// Text field that stays readable on the glass backdrop: a soft fill, a faint outline, ink-coloured text.
struct GlassField: ViewModifier {
    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .padding(.horizontal, 10)
            .frame(minHeight: 30)
            .background(Color.primary.opacity(0.09), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.22)))
    }
}

extension View {
    func glassField() -> some View { modifier(GlassField()) }
}

/// Asks for the Accessibility permission, which lets a right click on an aircraft reach the desktop menu.
struct RightClickPermission: View {
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "cursorarrow.click.2")
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 26)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(L("Uçağın üstünde sağ tık")).fontWeight(.medium)
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    if AXIsProcessTrusted() {
                        Label(L("İzin verildi"), systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                            .font(.callout)
                    } else {
                        Button(L("İzin ver…")) {
                            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
                        }
                    }
                }
                Text(L("Bir uçağın üstüne sağ tıklayınca normal masaüstü menüsünün açılması için macOS Erişilebilirlik izni gerekir. Başka bir şey için kullanılmaz. Vermezsen sağ tık iki kez gerekir."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
