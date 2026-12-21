import SwiftUI

/// Named places the menu can switch between.
struct ProfileSection: View {
    let current: FlightSettings?
    let prefs: AppPreferences
    let save: (FlightSettings) -> Void
    @State private var name = ""

    var body: some View {
        Section {
            ForEach(prefs.profiles) { profile in
                HStack {
                    VStack(alignment: .leading) {
                        Text(profile.name)
                        Text("\(profile.radius) NM").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(L("Kullan")) {
                        UserDefaults.standard.set(profile.name, forKey: "locationName")
                        UserDefaults.standard.set("\(profile.center.latitude),\(profile.center.longitude)", forKey: "locationNameFor")
                        save(FlightSettings(center: profile.center, radius: profile.radius))
                    }
                    Button(role: .destructive) { prefs.profiles.removeAll { $0.id == profile.id } } label: { Image(systemName: "trash") }
                        .accessibilityLabel(L("Sil: %@", profile.name))
                }
                .buttonStyle(.borderless)
            }
            HStack {
                TextField(L("Profil adı"), text: $name).glassField()
                Button(L("Şu anki konumu kaydet")) {
                    guard let current else { return }
                    prefs.profiles.append(LocationProfile(name: name.trimmingCharacters(in: .whitespaces), center: current.center, radius: current.radius))
                    name = ""
                }
                .disabled(current == nil || name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        } header: {
            Text(L("Konum profilleri"))
        } footer: {
            Text(L("Menüden tek tıkla profil değiştirirsin; ev, ofis gibi."))
        }
    }
}

/// Rules for the aircraft the user wants to hear about.
struct WatchSection: View {
    @Bindable var prefs: AppPreferences
    @State private var kind = WatchRule.Kind.type
    @State private var text = ""
    @State private var overhead = false

    var body: some View {
        Section {
            ForEach(prefs.watchRules) { rule in
                HStack {
                    Text(rule.kind.title).foregroundStyle(.secondary)
                    Text(rule.text.uppercased()).fontWeight(.medium)
                    if rule.overhead { Image(systemName: "arrow.up.to.line").help(L("Tepemden geçerken")) }
                    Spacer()
                    Button(role: .destructive) { prefs.watchRules.removeAll { $0.id == rule.id } } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(L("Sil: %@", rule.text))
                }
            }
            HStack {
                Picker("", selection: $kind) {
                    ForEach(WatchRule.Kind.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .frame(width: 120)
                TextField(kind.example, text: $text).glassField()
                Toggle(L("Tepemden geçerken"), isOn: $overhead).toggleStyle(.checkbox)
                Button(L("Ekle")) {
                    prefs.watchRules.append(WatchRule(kind: kind, text: text.trimmingCharacters(in: .whitespaces), overhead: overhead))
                    text = ""
                }
                .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if !prefs.watchRules.isEmpty {
                LabeledContent(L("Tepemden: en çok %d NM", Int(prefs.overheadNM))) {
                    Slider(value: $prefs.overheadNM, in: 1...20, step: 1).frame(width: 160)
                }
                LabeledContent(L("Tepemden: en çok %@ ft", Int(prefs.overheadFeet).formatted())) {
                    Slider(value: $prefs.overheadFeet, in: 1_000...40_000, step: 1_000).frame(width: 160)
                }
                LabeledContent(L("Aynı uçak için bekleme: %d dk", Int(prefs.watchCooldownMinutes))) {
                    Slider(value: $prefs.watchCooldownMinutes, in: 5...720, step: 5).frame(width: 160)
                }
            }
            Toggle(L("Sesli duyuru"), isOn: $prefs.speech)
        } header: {
            Text(L("İzleme listesi"))
        } footer: {
            Text(L("Eşleşen uçak yaklaşınca bildirim gelir. Havayolu için üç harfli kodu yaz (THY). Sesli duyuru acil durumlarda da konuşur."))
        }
    }
}
