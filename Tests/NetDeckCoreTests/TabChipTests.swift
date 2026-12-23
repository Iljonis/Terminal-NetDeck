@testable import NetDeckCore
import Testing

struct TabChipTests {
    @Test func elTituloSeCortaPorElCentroYLoMasLargoQueQuepa() {
        #expect("core-01".truncatedMiddle { $0.count <= 10 } == "core-01")
        #expect("pe-madrid-agregacion-02".truncatedMiddle { $0.count <= 9 } == "pe-m…n-02")
        #expect("core-01".truncatedMiddle { _ in false } == "…")
        #expect("~/datos/botones.txt".truncatedHead { $0.count <= 12 } == "…botones.txt")
        #expect("~/datos".truncatedHead { $0.count <= 12 } == "~/datos" && "~/datos".truncatedHead { _ in false } == "…")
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
