import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Réglages : profil, apparence, lecteur, paroles, son, bibliothèque.
struct SettingsView: View {
    @AppStorage("appFont") private var appFont = AppFont.standard.rawValue
    @AppStorage("skipSilence") private var skipSilence = true
    @AppStorage("floatingWindow") private var floatingWindow = true
    @ObservedObject private var analysis = AudioAnalysis.shared
    @AppStorage("homeTitleSize") private var homeTitleSize = 30.0
    @AppStorage(Season.switchKey) private var seasonWishes = true
    @State private var autoQueue = AutoQueue.enabled
    @State private var backupFile: URL?
    @State private var backupMessage: String?
    @State private var importingBackup = false
    @State private var pendingBackup: MusicBackup.Package?
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var player: AudioEngine
    @ObservedObject private var appearance = Appearance.shared
    @AppStorage("language") private var language = "system"
    @AppStorage("theme") private var theme = "system"
    @State private var pickingProfile = false
    @State private var importing = false
    @State private var showWifi = false
    @State private var showEqualizer = false
    @State private var customColor = Color.pink

    var body: some View {
        NavigationStack {
            Form {
                profileSection
                appearanceSection
                playerSection
                autoSection
                backupSection
                lyricsSection
                Section {
                    HStack {
                        Text(L("Taille du titre"))
                        Spacer()
                        Text("\(Int(homeTitleSize))").foregroundColor(.secondary)
                    }
                    Slider(value: $homeTitleSize, in: 10...42, step: 1)
                    if homeTitleSize != 30 {
                        Button(L("Rétablir la taille par défaut")) { homeTitleSize = 30 }
                    }
                    Toggle(L("Vœux des fêtes"), isOn: $seasonWishes)
                } header: {
                    Text(L("Accueil"))
                }

                Section {
                    Button {
                        showEqualizer = true
                    } label: {
                        HStack {
                            SettingsLabel(title: L("Égaliseur et vitesse"), icon: "slider.vertical.3", color: .orange)
                            Spacer()
                            Text(player.eqEnabled ? L(AudioEngine.presets.first { $0.id == player.eqPreset }?.name ?? "Personnalisé") : L("Désactivé"))
                                .foregroundColor(.secondary)
                        }
                    }
                    .foregroundColor(.primary)
                } header: {
                    Text(L("Son"))
                }
                librarySection
                Section {
                    Picker(selection: $language) {
                        Text(L("Langue du téléphone")).tag("system")
                        ForEach(Lang.supported, id: \.self) { code in
                            Text(Lang.name(code)).tag(code)
                        }
                    } label: {
                        SettingsLabel(title: L("Langue"), icon: "globe", color: .blue)
                    }
                    Picker(selection: $theme) {
                        Text(L("Automatique (système)")).tag("system")
                        Text(L("Clair")).tag("light")
                        Text(L("Sombre")).tag("dark")
                    } label: {
                        SettingsLabel(title: L("Thème"), icon: "circle.lefthalf.filled", color: .indigo)
                    }
                } header: {
                    Text(L("Général"))
                }
                aboutSection
            }
            .miniPlayerInset()
            .fileImporter(isPresented: $importingBackup, allowedContentTypes: [.json]) { result in
                switch result {
                case .success(let url):
                    if let package = MusicBackup.read(url) {
                        pendingBackup = package
                    } else {
                        backupMessage = L("Ce fichier n'est pas une sauvegarde Music.")
                    }
                case .failure(let error):
                    backupMessage = error.localizedDescription
                }
            }
            .confirmationDialog(L("Restaurer cette sauvegarde ?"), isPresented: Binding(
                get: { pendingBackup != nil }, set: { if !$0 { pendingBackup = nil } }), titleVisibility: .visible) {
                Button(L("Ajouter à ce qui existe")) {
                    if let package = pendingBackup { MusicBackup.restore(package, merge: true) }
                    pendingBackup = nil
                    backupMessage = L("Sauvegarde restaurée.")
                }
                Button(L("Tout remplacer"), role: .destructive) {
                    if let package = pendingBackup { MusicBackup.restore(package, merge: false) }
                    pendingBackup = nil
                    backupMessage = L("Sauvegarde restaurée.")
                }
                Button(L("Annuler"), role: .cancel) { pendingBackup = nil }
            }
            .navigationTitle(L("Réglages"))
            .importer(isPresented: $importing)
            .sheet(isPresented: $showWifi) {
                WifiTransferView()
            }
            .sheet(isPresented: $showEqualizer) {
                EqualizerView().environmentObject(player)
            }
            .photoSheet(isPresented: $pickingProfile) { image in
                withAnimation { appearance.setProfileImage(image) }
                AppState.shared.show(L("Photo enregistrée."), .ok)
            }
            .onAppear { customColor = appearance.accent }
        }
    }

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    // MARK: - Profil

    private var profileSection: some View {
        Section {
            HStack(spacing: 16) {
                Button {
                    pickingProfile = true
                } label: {
                    ZStack(alignment: .bottomTrailing) {
                        ProfileAvatar(size: 76)
                        Image(systemName: "camera.fill")
                            .font(.ui(size: 12, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(Color.accentColor))
                    }
                }
                .buttonStyle(.plain)
                VStack(alignment: .leading, spacing: 6) {
                    TextField(L("Votre prénom"), text: $appearance.userName)
                        .font(.ui(size: 20, weight: .bold))
                        .textInputAutocapitalization(.words)
                    Text(library.storageText())
                        .font(.ui(size: 13))
                        .foregroundColor(.secondary)
                }
            }
            .padding(.vertical, 6)
            if appearance.profileImage != nil {
                Button(role: .destructive) {
                    appearance.setProfileImage(nil)
                } label: {
                    Text(L("Retirer la photo de profil"))
                }
            }
        } header: {
            Text(L("Profil"))
        }
    }

    // MARK: - Apparence

    private var appearanceSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Text(L("Couleur"))
                    .font(.ui(size: 15, weight: .medium))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Appearance.accents, id: \.self) { hex in
                            Button {
                                withAnimation(.spring(response: 0.3)) { appearance.accentHex = hex }
                                customColor = Color(hex: hex)
                            } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 34, height: 34)
                                    .overlay(
                                        Circle().stroke(Color.primary, lineWidth: appearance.accentHex == hex ? 3 : 0)
                                            .padding(-4)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                        ColorPicker("", selection: $customColor, supportsOpacity: false)
                            .labelsHidden()
                            .onChange(of: customColor) { color in
                                let hex = color.hex
                                if hex != appearance.accentHex { appearance.accentHex = hex }
                            }
                    }
                    .padding(6)
                }
            }
            .padding(.vertical, 4)
            Toggle(isOn: $appearance.animations) {
                SettingsLabel(title: L("Animations"), icon: "sparkles", color: .purple)
            }
        } header: {
            Text(L("Apparence"))
        }
    }

    // MARK: - Lecteur

    @ViewBuilder
    private var playerSection: some View {
        Section {
            NavigationLink {
                BackgroundPicker()
            } label: {
                HStack {
                    SettingsLabel(title: L("Fond du lecteur"), icon: appearance.background.icon, color: .pink)
                    Spacer()
                    Text(appearance.background.name).foregroundColor(.secondary)
                }
            }
            Picker(selection: $appFont) {
                ForEach(AppFont.allCases) { font in
                    Text(font.name).font(font.sample()).tag(font.rawValue)
                }
            } label: {
                SettingsLabel(title: L("Police"), icon: "textformat", color: .pink)
            }
            .pickerStyle(.navigationLink)
            FontScaleSlider()
            Picker(selection: $appearance.coverStyle) {
                ForEach(Appearance.CoverStyle.allCases) { style in
                    Text(style.name).tag(style)
                }
            } label: {
                SettingsLabel(title: L("Pochette"), icon: "opticaldisc", color: .teal)
            }
            Picker(selection: $appearance.visualizer) {
                ForEach(Appearance.Visualizer.allCases) { style in
                    Text(style.name).tag(style)
                }
            } label: {
                SettingsLabel(title: L("Visualiseur"), icon: "waveform", color: .green)
            }
            VStack(alignment: .leading, spacing: 6) {
                SettingsLabel(title: L("Assombrir le fond"), icon: "sun.min.fill", color: .gray)
                Slider(value: $appearance.backgroundDim, in: 0...0.8)
            }
        } header: {
            Text(L("Lecteur"))
        }
        MusicStyleIntervalsSection()
    }

    // MARK: - À propos (même ordre que dans Cinevo)

    private var aboutSection: some View {
        Section {
            ShareLink(item: L("J'utilise Music pour écouter ma musique hors ligne. Essayez-la !")) {
                SettingsLabel(title: L("Partager Music"), icon: "square.and.arrow.up", color: .pink)
            }
            .foregroundColor(.primary)
            if let mail = URL(string: "mailto:kwadioh@gmail.com?subject=Music") {
                Link(destination: mail) {
                    SettingsLabel(title: L("Envoyer un avis"), icon: "envelope.fill", color: .blue)
                }
                .foregroundColor(.primary)
            }
            NavigationLink {
                ChangelogView()
            } label: {
                SettingsLabel(title: L("Historique des nouveautés"), icon: "clock.arrow.circlepath", color: .teal)
            }
            NavigationLink {
                AppIconView()
            } label: {
                SettingsLabel(title: L("Icône de l'application"), icon: "app.dashed", color: .pink)
            }
            NavigationLink {
                AppNameView()
            } label: {
                SettingsLabel(title: L("Nom de l'application"), icon: "character.cursor.ibeam", color: .purple)
            }
            NavigationLink {
                UpdatesView()
            } label: {
                SettingsLabel(title: L("Mises à jour"), icon: "arrow.down.circle.fill", color: .green)
            }
            NavigationLink {
                AudioLogView()
            } label: {
                SettingsLabel(title: L("Journal du lecteur"), icon: "list.bullet.rectangle", color: .gray)
            }
            NavigationLink {
                MusicHelpView()
            } label: {
                SettingsLabel(title: L("Aide"), icon: "questionmark.circle.fill", color: .orange)
            }
            NavigationLink {
                RateAppView()
            } label: {
                SettingsLabel(title: L("Évaluer l'application"), icon: "star.fill", color: .yellow)
            }
            NavigationLink {
                OtherAppView()
            } label: {
                SettingsLabel(title: L("Nos applications"), icon: "square.grid.2x2.fill", color: .indigo)
            }
            NavigationLink {
                MusicAboutView()
            } label: {
                SettingsLabel(title: L("À propos"), icon: "info.circle.fill", color: .gray)
            }
        }
    }

    // MARK: - Sauvegarde

    private var backupSection: some View {
        Section {
            Button {
                backupFile = MusicBackup.export()
                if backupFile == nil { backupMessage = L("La sauvegarde n'a pas pu être créée.") }
            } label: {
                SettingsLabel(title: L("Créer une sauvegarde"), icon: "arrow.up.doc.fill", color: .green)
            }
            .foregroundColor(.primary)
            if let file = backupFile {
                ShareLink(item: file) {
                    SettingsLabel(title: L("Partager la sauvegarde"), icon: "square.and.arrow.up", color: .blue)
                }
            }
            Button {
                importingBackup = true
            } label: {
                SettingsLabel(title: L("Restaurer une sauvegarde…"), icon: "arrow.down.doc.fill", color: .orange)
            }
            .foregroundColor(.primary)
            if let message = backupMessage {
                Text(message).font(.ui(.footnote)).foregroundStyle(.secondary)
            }
        } header: {
            Text(L("Sauvegarde"))
        }
    }

    // MARK: - Suite automatique et analyse

    private var autoSection: some View {
        Section {
            Toggle(isOn: $autoQueue) {
                SettingsLabel(title: L("Suite automatique"), icon: "infinity", color: .pink)
            }
            .onChange(of: autoQueue) { value in AutoQueue.enabled = value }
            Toggle(isOn: Binding(get: { player.normalizeVolume }, set: { player.setNormalizeVolume($0) })) {
                SettingsLabel(title: L("Volume égalisé"), icon: "speaker.wave.2.fill", color: .orange)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    SettingsLabel(title: L("Fondu enchaîné"), icon: "arrow.left.arrow.right", color: .blue)
                    Spacer()
                    Text(player.crossfade == 0 ? L("Désactivé") : L("{seconds} s", ["seconds": "\(Int(player.crossfade))"]))
                        .foregroundColor(.secondary)
                }
                Slider(value: Binding(get: { player.crossfade }, set: { player.setCrossfade($0) }), in: 0...12, step: 1)
            }
            Toggle(isOn: $skipSilence) {
                SettingsLabel(title: L("Sauter les silences (début et fin)"), icon: "forward.end.alt.fill", color: .mint)
            }
            Toggle(isOn: $floatingWindow) {
                SettingsLabel(title: L("Fenêtre flottante hors de l'app"), icon: "pip", color: .pink)
            }
            .onChange(of: floatingWindow) { _ in FloatingPlayer.shared.applySetting() }
            if analysis.running {
                VStack(alignment: .leading, spacing: 6) {
                    ProgressView(value: analysis.progress)
                    HStack {
                        Text(L("Analyse en cours… {count} morceau(x) restant(s)", ["count": "\(analysis.remaining)"]))
                            .font(.ui(size: 12))
                            .foregroundColor(.secondary)
                        Spacer()
                        Button(L("Arrêter")) { analysis.cancel() }
                            .font(.ui(size: 12, weight: .semibold))
                    }
                }
            } else {
                Button {
                    analysis.analyzeAll(library.songs)
                } label: {
                    SettingsLabel(title: L("Analyser ma bibliothèque"), icon: "waveform.badge.magnifyingglass", color: .teal)
                }
                .foregroundColor(.primary)
                .disabled(analysis.pending(in: library.songs).isEmpty)
                Button(role: .destructive) {
                    analysis.forget()
                } label: {
                    SettingsLabel(title: L("Effacer les mesures"), icon: "trash", color: .red)
                }
            }
        } header: {
            Text(L("Suite automatique et ambiances"))
        }
    }

    // MARK: - Paroles

    private var lyricsSection: some View {
        Section {
            Toggle(isOn: $appearance.lyricsAuto) {
                SettingsLabel(title: L("Chercher les paroles automatiquement"), icon: "quote.bubble.fill", color: .blue)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    SettingsLabel(title: L("Taille des paroles"), icon: "textformat.size", color: .indigo)
                    Spacer()
                    Text("\(Int(appearance.lyricsSize))").foregroundColor(.secondary)
                }
                Slider(value: $appearance.lyricsSize, in: 10...38, step: 1)
            }
        } header: {
            Text(L("Paroles"))
        }
    }

    // MARK: - Bibliothèque

    private var librarySection: some View {
        Section {
            NavigationLink {
                SourcesView()
            } label: {
                HStack {
                    SettingsLabel(title: L("Sources de musique"), icon: "music.note.house.fill", color: .pink)
                    Spacer()
                    Text("\(library.linkedFolders.count + (library.mediaLibraryEnabled ? 1 : 0) + 1)")
                        .foregroundColor(.secondary)
                }
            }
            Button {
                importing = true
            } label: {
                SettingsLabel(title: L("Importer depuis Fichiers"), icon: "square.and.arrow.down.fill", color: .accentColor)
            }
            .foregroundColor(.primary)
            Button {
                showWifi = true
            } label: {
                SettingsLabel(title: L("Transfert Wi-Fi depuis l'ordinateur"), icon: "wifi", color: .blue)
            }
            .foregroundColor(.primary)
            Button {
                library.scan(force: true) { added in
                    AppState.shared.show(added > 0 ? L("{count} nouveau(x) morceau(x).", ["count": "\(added)"])
                                         : L("Bibliothèque à jour."), .ok)
                }
            } label: {
                SettingsLabel(title: L("Actualiser la bibliothèque"), icon: "arrow.clockwise", color: .green)
            }
            .foregroundColor(.primary)
            Button {
                library.openInFiles()
            } label: {
                SettingsLabel(title: L("Ouvrir dans Fichiers"), icon: "folder.fill", color: .blue)
            }
            .foregroundColor(.primary)
            NavigationLink {
                LibraryCleanupView()
            } label: {
                SettingsLabel(title: L("Nettoyer la bibliothèque"), icon: "sparkles.rectangle.stack.fill", color: .orange)
            }
        } header: {
            Text(L("Bibliothèque"))
        }
    }
}

/// Choix du fond du lecteur, avec aperçu animé.
struct BackgroundPicker: View {
    @EnvironmentObject var player: AudioEngine
    @ObservedObject private var appearance = Appearance.shared
    @State private var picking = false
    @State private var askingPhoto = false
    @AppStorage("hideCover") private var hideCover = false

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                ForEach(Appearance.Background.allCases) { style in
                    if style == .photo {
                        Button {
                            // Une photo existe déjà : la reprendre ou en choisir une autre.
                            if appearance.playerImage != nil { askingPhoto = true } else { picking = true }
                        } label: {
                            tile(style)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            withAnimation { appearance.background = style }
                        } label: {
                            tile(style)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(16)
            Toggle(L("Cacher la pochette"), isOn: $hideCover)
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
            if appearance.playerImage != nil {
                Button(role: .destructive) {
                    appearance.setPlayerImage(nil)
                } label: {
                    Text(L("Retirer ma photo du lecteur"))
                }
                .padding(.bottom, 20)
            }
            Text(L("Choisissez « Ma photo » pour mettre une de vos photos en fond du lecteur, avec un lent effet de zoom."))
                .font(.ui(size: 13))
                .foregroundColor(.secondary)
                .padding(.horizontal, 24)
        }
        .miniPlayerInset()
        .navigationTitle(L("Fond du lecteur"))
        .confirmationDialog(L("Ma photo"), isPresented: $askingPhoto, titleVisibility: .visible) {
            Button(L("Utiliser la photo actuelle")) { withAnimation { appearance.background = .photo } }
            Button(L("Changer de photo")) { picking = true }
            Button(L("Annuler"), role: .cancel) {}
        }
        .photoSheet(isPresented: $picking) { image in
            withAnimation { appearance.setPlayerImage(image) }
            AppState.shared.show(L("Photo enregistrée."), .ok)
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private func tile(_ style: Appearance.Background) -> some View {
        let colors = LibraryStore.shared.colors(for: player.current)
        return VStack(spacing: 8) {
            ZStack {
                switch style {
                case .aurora:
                    AuroraView(colors: colors, animated: appearance.animations)
                case .artwork:
                    ArtworkBackdrop(url: player.current.flatMap { LibraryStore.shared.artworkURL($0) }, colors: colors,
                                    animated: appearance.animations)
                case .photo:
                    if let image = appearance.playerImage {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        LinearGradient(colors: [.gray, .black], startPoint: .top, endPoint: .bottom)
                        Image(systemName: "plus.circle.fill").font(.ui(size: 30)).foregroundColor(.white)
                    }
                case .gradient:
                    RainbowBackdrop(colors: colors, animated: appearance.animations)
                case .black:
                    Color.black
                }
            }
            .frame(height: 200)
            .background(Color.black)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.accentColor, lineWidth: appearance.background == style ? 4 : 0)
            )
            Label(style.name, systemImage: style.icon)
                .font(.ui(size: 14, weight: .semibold))
        }
    }
}

/// Où Music cherche les sons : son dossier, la musique de l'iPhone, des dossiers liés.
struct SourcesView: View {
    @EnvironmentObject var library: LibraryStore
    @State private var linking = false
    /// L'interrupteur suit le réglage enregistré : il ne revient plus tout seul en arrière.
    @AppStorage("useMediaLibrary") private var useMediaLibrary = true

    var body: some View {
        List {
            Section {
                HStack {
                    SettingsLabel(title: L("Dossier de Music"), icon: "folder.fill", color: .blue)
                    Spacer()
                    Text("\(library.songs.filter { $0.source == "doc" }.count)").foregroundColor(.secondary)
                }
            }
            Section {
                Toggle(isOn: Binding(get: { useMediaLibrary }, set: { on in
                    useMediaLibrary = on
                    library.enableMediaLibrary(on)
                })) {
                    SettingsLabel(title: L("Musique de l'iPhone"), icon: "music.note", color: .red)
                }
            }
            Section {
                ForEach(library.linkedFolders) { folder in
                    HStack {
                        SettingsLabel(title: folder.name, icon: "folder.badge.gearshape", color: .orange)
                        Spacer()
                        Text("\(library.songs.filter { $0.folderID == folder.id }.count)").foregroundColor(.secondary)
                    }
                }
                .onDelete { offsets in
                    for offset in offsets { library.unlinkFolder(library.linkedFolders[offset].id) }
                }
                Button {
                    linking = true
                } label: {
                    Label(L("Relier un dossier…"), systemImage: "plus.circle.fill")
                }
            } header: {
                Text(L("Dossiers liés"))
            }
        }
        .miniPlayerInset()
        .navigationTitle(L("Sources de musique"))
        .fileImporter(isPresented: $linking, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first {
                library.linkFolder(url)
            }
        }
    }
}

/// Aide : les gestes et les astuces principales.
struct MusicHelpView: View {
    private let tips: [(String, String)] = [
        ("hand.draw.fill", "Sur le mini-lecteur : glisser à gauche ou à droite change de morceau, vers le haut ouvre le lecteur, vers le bas le range en bulle."),
        ("xmark.circle.fill", "La petite croix de la bulle arrête la lecture et la ferme."),
        ("wand.and.stars", "Sous la pochette : Pochette, Visuel et Fond changent le style d'un toucher ; Auto les change tout seuls."),
        ("pip", "En quittant Music pendant la lecture, une fenêtre flottante garde la pochette et la pause à portée de main."),
        ("folder.fill", "Réglages › Sources de musique : ajoutez la musique de l'iPhone ou reliez un dossier de l'app Fichiers."),
        ("arrow.down.circle.fill", "Réglages › Mises à jour : la nouvelle version s'installe par-dessus, sans perdre vos morceaux."),
    ]

    var body: some View {
        List(tips, id: \.1) { tip in
            Label(L(tip.1), systemImage: tip.0)
                .padding(.vertical, 4)
        }
        .navigationTitle(L("Aide"))
    }
}

/// À propos : nom, version et auteur.
struct MusicAboutView: View {
    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? ""
        return build.isEmpty ? short : "\(short) (\(build))"
    }

    var body: some View {
        List {
            Section {
                VStack(spacing: 10) {
                    Image(systemName: "music.note")
                        .font(.system(size: 44, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 96, height: 96)
                        .background(RoundedRectangle(cornerRadius: 24).fill(LinearGradient(colors: [.pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing)))
                    Text(AppName.current).font(.ui(size: 24, weight: .bold))
                    Text(L("Version {version}", ["version": version])).foregroundColor(.secondary)
                    Text(L("Votre musique, hors ligne, sans publicité.")).font(.ui(.footnote)).foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }
            Section {
                HStack {
                    Text(L("Développeur"))
                    Spacer()
                    Text("Faxel Kwadio").foregroundColor(.secondary)
                }
            }
        }
        .navigationTitle(L("À propos"))
    }
}
