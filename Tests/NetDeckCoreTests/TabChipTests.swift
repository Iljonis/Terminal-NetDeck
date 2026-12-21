@testable import NetDeckCore
import Testing

struct TabChipTests {
    @Test func elTituloSeCortaPorElCentroYLoMasLargoQueQuepa() {
        #expect("core-01".truncatedMiddle { $0.count <= 10 } == "core-01")
        #expect("pe-madrid-agregacion-02".truncatedMiddle { $0.count <= 9 } == "pe-m…n-02")
        #expect("core-01".truncatedMiddle { _ in false } == "…")
    }

    @Test func soloLosAvisosQueEsperanDejanLlave() {
        let ref = CredentialRef.named("AD")
        #expect(PasswordAutomation.Event.typed(ref).notice == nil)
        #expect(PasswordAutomation.Event.cancelled.notice == nil)
        #expect(PasswordAutomation.Event.failed(ref).notice == .failed(ref))
        #expect(PasswordAutomation.Event.suggested(ref).status(in: "core-01") == nil)
        #expect(PasswordAutomation.Event.typed(ref).status(in: "core-01")?.contains("core-01") == true)
    }
}

@Test func lasCapasDelHaloApiladasDanSusAros() {
    let aros = NeonGlow.rings(radius: 12, opacity: 0.75, count: 12)
    let capas = NeonGlow.layers(radius: 12, opacity: 0.75, count: 12)
    #expect(capas.count == aros.count)
    var luz = 0.0
    for (capa, aro) in zip(capas, aros.reversed()) {
        luz = 1 - (1 - luz) * (1 - capa.alpha)
        #expect(abs(luz - aro.alpha) < 1e-9)
        #expect(capa.inner == aro.inner && capa.width == aro.width)
    }
}
