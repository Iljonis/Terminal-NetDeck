import Foundation

/// Qué columnas de la lista del explorador caben en un panel de `width` puntos. El nombre es lo que se busca: si
/// las demás columnas lo dejan por debajo de `nameMinimum` se quitan (primero Permisos y Propietario, luego
/// Modificado; Tamaño, sólo por debajo de `nameFloor`) en vez de dejar un «s…fg». Sólo decide qué se ve; cada app las pinta.
public struct ExplorerColumns: Equatable, Sendable {
    public let size: Bool
    public let permissions: Bool
    public let modified: Bool

    /// Margen de la fila a cada lado y anchos fijos de las columnas (los mismos que usa la lista).
    public static let rowPadding = 20.0
    public static let sizeWidth = 90.0
    /// Lo mínimo para el nombre: unos 20 caracteres con su icono y la flecha.
    public static let nameMinimum = 190.0
    /// Con menos de esto (unos 15 caracteres) se quita hasta Tamaño: los dos paneles en la vista dividida.
    public static let nameFloor = 150.0
    public static let modifiedWidth = 136.0
    /// Hueco a la izquierda de Modificado cuando va justo detrás de Tamaño (sin Permisos ni Propietario entre medias).
    public static let modifiedGap = 14.0
    public static let permissionsWidth = 104.0 + 14.0 + 130.0

    public init(size: Bool = true, permissions: Bool, modified: Bool) {
        self.size = size
        self.permissions = permissions
        self.modified = modified
    }

    /// `compact` (el panel estrecho junto al terminal): sólo nombre y tamaño. `twoPane` (el explorador de dos
    /// paneles) nunca enseña Permisos ni Propietario.
    public static func fit(width: Double, compact: Bool, twoPane: Bool) -> ExplorerColumns {
        guard !compact else { return ExplorerColumns(permissions: false, modified: false) }
        let name = width - rowPadding - sizeWidth
        let size = name >= nameFloor || width <= 0              // (0: aún sin medir)
        var spare = name - nameMinimum
        let modifiedNeeds = modifiedWidth + modifiedGap
        let modified = spare >= modifiedNeeds
        if modified { spare -= modifiedNeeds }
        return ExplorerColumns(size: size, permissions: modified && !twoPane && spare >= permissionsWidth, modified: modified)
    }
}
