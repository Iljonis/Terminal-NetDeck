import Observation

/// El `body` de SwiftUI para lo que se pinta a mano: `pintar` ahora y otra vez, ya con el cambio hecho, cuando cambia algo
/// `@Observable` de lo que ha mirado. // no verificado en Windows
@MainActor
final class Pintor {
    private let pintar: () -> Void
    private var turno = 0

    init(_ pintar: @escaping () -> Void) { self.pintar = pintar }

    func ya() {
        turno += 1
        let este = turno
        withObservationTracking(pintar) { [weak self] in
            Task { @MainActor in
                if let self, self.turno == este { self.ya() }
            }
        }
    }
}
