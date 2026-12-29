import Testing
@testable import NetDeckCore

@Suite struct ExplorerColumnsTests {
    /// Un panel de la pantalla dividida (unos 560 pt) enseñaba las cinco columnas y dejaba el nombre en «s…fg».
    @Test func panelDeLaPantallaDivididaNoAplastaElNombre() {
        let c = ExplorerColumns.fit(width: 560, compact: false, twoPane: false)
        #expect(c == ExplorerColumns(permissions: false, modified: true))
    }

    /// Con sitio de sobra salen todas, como antes.
    @Test func panelAnchoEnseñaTodo() {
        #expect(ExplorerColumns.fit(width: 930, compact: false, twoPane: false) == ExplorerColumns(permissions: true, modified: true))
        #expect(ExplorerColumns.fit(width: 698, compact: false, twoPane: false).permissions)
        #expect(!ExplorerColumns.fit(width: 697, compact: false, twoPane: false).permissions)
    }

    /// El panel estrecho junto al terminal sólo lleva nombre y tamaño, sea cual sea el ancho.
    @Test func panelCompactoSoloNombreYTamano() {
        #expect(ExplorerColumns.fit(width: 2000, compact: true, twoPane: false) == ExplorerColumns(permissions: false, modified: false))
    }

    /// El explorador de dos paneles no enseña Permisos y quita Modificado cuando el nombre se quedaría sin sitio.
    @Test func dosPanelesSinPermisosYSinModificadoSiNoCabe() {
        #expect(ExplorerColumns.fit(width: 900, compact: false, twoPane: true) == ExplorerColumns(permissions: false, modified: true))
        #expect(ExplorerColumns.fit(width: 450, compact: false, twoPane: true) == ExplorerColumns(permissions: false, modified: true))
        #expect(ExplorerColumns.fit(width: 449, compact: false, twoPane: true) == ExplorerColumns(permissions: false, modified: false))
    }

    /// Los dos paneles en media pantalla de 1280: antes el nombre que «sw…fg» con sus bytes al lado. El lateral no cambia.
    @Test func panelMuyEstrechoSoloElNombre() {
        #expect(ExplorerColumns.fit(width: 260, compact: false, twoPane: true) == ExplorerColumns(permissions: false, modified: false))
        #expect(ExplorerColumns.fit(width: 259, compact: false, twoPane: true)
                == ExplorerColumns(size: false, permissions: false, modified: false))
        #expect(ExplorerColumns.fit(width: 259, compact: true, twoPane: false).size)
    }

    /// Un ancho todavía sin medir (0) o negativo no rompe nada: sólo nombre y tamaño.
    @Test func anchoSinMedir() {
        #expect(ExplorerColumns.fit(width: 0, compact: false, twoPane: false) == ExplorerColumns(permissions: false, modified: false))
        #expect(ExplorerColumns.fit(width: -50, compact: false, twoPane: true) == ExplorerColumns(permissions: false, modified: false))
    }
}
