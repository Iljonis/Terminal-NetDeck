import Testing
@testable import NetDeckCore

/// Reconocer el «Unable to negotiate … no matching … found» de ssh y si lo arregla «Equipo antiguo».
@Suite struct LegacySSHTests {
    @Test func intercambioDeClavesViejo() {
        let salida = "Unable to negotiate with 192.0.2.10 port 22: no matching key exchange method found. Their offer: diffie-hellman-group-exchange-sha1\r\n"
        let r = LegacySSH.refusal(in: salida)
        #expect(r == .init(kind: "key exchange method", offer: "diffie-hellman-group-exchange-sha1", fixable: true))
    }

    @Test func otrosTiposQueArregla() {
        let clave = LegacySSH.refusal(in: "Unable to negotiate with core-01 port 2222: no matching host key type found. Their offer: ssh-rsa")
        #expect(clave?.kind == "host key type" && clave?.fixable == true)
        let cifrado = LegacySSH.refusal(in: "x\nUnable to negotiate with 198.51.100.7 port 22: no matching cipher found. Their offer: aes128-cbc,3des-cbc\n")
        #expect(cifrado?.kind == "cipher" && cifrado?.offer == "aes128-cbc,3des-cbc" && cifrado?.fixable == true)
        let mac = LegacySSH.refusal(in: "Unable to negotiate with 203.0.113.5 port 22: no matching MAC found. Their offer: hmac-md5,hmac-sha1")
        #expect(mac?.fixable == true)
    }

    @Test func loQueNoArregla() {
        let dss = LegacySSH.refusal(in: "Unable to negotiate with 192.0.2.10 port 22: no matching host key type found. Their offer: ssh-dss")
        #expect(dss?.kind == "host key type" && dss?.fixable == false)
    }

    @Test func salidaNormal() {
        #expect(LegacySSH.refusal(in: "") == nil)
        #expect(LegacySSH.refusal(in: "Permission denied (publickey,password).") == nil)
        #expect(LegacySSH.refusal(in: "core-01# show run | i no matching key exchange method found") == nil)
    }

    @Test func algoritmosDeEquipoAntiguo() {
        #expect(LegacySSH.legacyAlgorithms.isSuperset(of: ["diffie-hellman-group-exchange-sha1", "diffie-hellman-group1-sha1",
                                                         "ssh-rsa", "aes128-cbc", "3des-cbc", "hmac-sha1"]))
        #expect(!LegacySSH.legacyAlgorithms.contains("ssh-dss"))
    }
}
