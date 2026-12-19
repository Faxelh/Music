import Foundation
import UIKit

/// Économie d'énergie pour les animations (visualiseurs, fonds animés) : moins d'images par seconde
/// quand le téléphone chauffe ou est en mode Économie d'énergie, jamais plus de 30 images par seconde,
/// et rien du tout quand l'app est en arrière-plan. Le téléphone chauffe moins et la batterie dure plus.
enum Energy {
    /// Intervalle entre deux images (secondes), ajusté à l'état du téléphone.
    static func interval(_ wanted: Double) -> Double {
        var value = max(wanted, 1.0 / 30)
        let info = ProcessInfo.processInfo
        switch info.thermalState {
        case .critical: value = max(value, 1.0 / 6)
        case .serious: value = max(value, 1.0 / 12)
        case .fair: value = max(value, 1.0 / 20)
        default: break
        }
        if info.isLowPowerModeEnabled { value = max(value, 1.0 / 12) }
        return value
    }

    /// Vrai quand l'app n'est pas au premier plan : les animations s'arrêtent.
    static var paused: Bool {
        guard Thread.isMainThread else { return false }
        return UIApplication.shared.applicationState == .background
    }
}
