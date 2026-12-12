import SwiftUI
import UIKit

/// Une icône d'app au choix (jeux d'icônes alternatifs du projet : Resources/Assets.xcassets).
struct AppIconOption: Identifiable {
    let id: String        // nom du jeu d'icônes ; "" = icône d'origine
    let name: String      // nom affiché (français, traduit par L)
    var preview: String { id.isEmpty ? "PreviewIconOriginal" : "Preview" + id }

    static let all: [AppIconOption] = [
        AppIconOption(id: "", name: "Original"),
        AppIconOption(id: "IconBarres", name: "Barres"),
        AppIconOption(id: "IconNote", name: "Note"),
        AppIconOption(id: "IconVinyle", name: "Vinyle"),
        AppIconOption(id: "IconOnde", name: "Onde"),
        AppIconOption(id: "IconEgaliseur", name: "Égaliseur"),
        AppIconOption(id: "IconCasque", name: "Casque"),
        AppIconOption(id: "IconCoeur", name: "Coup de cœur"),
        AppIconOption(id: "IconLecture", name: "Lecture"),
        AppIconOption(id: "IconSpectre", name: "Spectre"),
        AppIconOption(id: "IconCassette", name: "Cassette"),
        AppIconOption(id: "IconMicro", name: "Micro"),
        AppIconOption(id: "IconDuoNotes", name: "Double croche"),
        AppIconOption(id: "IconNeon", name: "Néon"),
        AppIconOption(id: "IconContour", name: "Contour"),
        AppIconOption(id: "IconGraphite", name: "Graphite"),
        AppIconOption(id: "IconClair", name: "Clair")
    ]
}

extension AppIconOption {
    /// Après une mise à jour, l'icône choisie autrefois peut ne plus exister : iOS garde
    /// son nom et l'app peut refuser de s'ouvrir. On revient alors à l'icône d'origine.
    static func repairIfNeeded() {
        guard UIApplication.shared.supportsAlternateIcons,
              let current = UIApplication.shared.alternateIconName else { return }
        guard !all.contains(where: { $0.id == current }) else { return }
        UIApplication.shared.setAlternateIconName(nil) { _ in }
    }
}

/// Réglages › Icône de l'application : grille d'icônes, comme SideStore.
/// iOS demande lui-même une confirmation quand l'icône change.
struct AppIconView: View {
    @State private var current: String = UIApplication.shared.alternateIconName ?? ""
    @State private var errorText: String?

    private let columns = [GridItem(.adaptive(minimum: 92), spacing: 18)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 20) {
                ForEach(AppIconOption.all) { option in
                    Button { choose(option) } label: { tile(option) }
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)

            Text(L("Touchez une icône pour la mettre sur l'écran d'accueil. iOS affiche une confirmation."))
                .font(.ui(.footnote))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
                .padding(.vertical, 22)
        }
        .navigationTitle(L("Icône de l'application"))
        .navigationBarTitleDisplayMode(.inline)
        .alert(L("Changement d'icône impossible"), isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    @ViewBuilder
    private func tile(_ option: AppIconOption) -> some View {
        let picked = current == option.id
        let accent: Color = .purple
        let border: Color = picked ? accent : Color.primary.opacity(0.12)
        let width: CGFloat = picked ? 3 : 1
        let label: Color = picked ? accent : Color.primary
        VStack(spacing: 8) {
            ZStack(alignment: .bottomTrailing) {
                Image(option.preview)
                    .resizable()
                    .aspectRatio(1, contentMode: .fit)
                    .frame(width: 84, height: 84)
                    .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 19, style: .continuous)
                            .stroke(border, lineWidth: width)
                    )
                if picked {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.ui(size: 22))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(Color.white, accent)
                        .offset(x: 6, y: 6)
                }
            }
            Text(L(option.name))
                .font(.ui(.caption))
                .foregroundColor(label)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(height: 30, alignment: .top)
        }
        .contentShape(Rectangle())
    }

    private func choose(_ option: AppIconOption) {
        guard option.id != current else { return }
        guard UIApplication.shared.supportsAlternateIcons else {
            errorText = L("Cet appareil ne permet pas de changer l'icône.")
            return
        }
        UIApplication.shared.setAlternateIconName(option.id.isEmpty ? nil : option.id) { error in
            DispatchQueue.main.async {
                if let error {
                    errorText = error.localizedDescription
                } else {
                    current = UIApplication.shared.alternateIconName ?? ""
                }
            }
        }
    }
}
