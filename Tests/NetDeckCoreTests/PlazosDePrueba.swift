import Foundation

/// Los plazos de las pruebas, según para qué sirven. Un plazo corto frente al reloj hace que una prueba falle sólo por
/// tener el runner cargado (en la CI, un paso normal con un `sftp-server` real o un hilo que tarda en despertar
/// llegaron a pasar de 2 s), así que:
/// - Lo que el código bajo prueba espera de verdad (un servidor que no contesta) se simula SIN esperar: el doble lanza
///   `RemoteTimeout` al instante, que es lo que produce el plazo real.
/// - Lo que sólo es una red de seguridad para que una prueba rota no cuelgue el runner (un hilo bloqueado a la espera
///   de que otro lo libere) usa `guardaDeSeguridad`: una regresión real lo agota entero, una máquina lenta no.
/// - Lo que sí depende del reloj (que un plazo corte una espera) se prueba con dobles en memoria, donde un paso normal
///   no puede tardar nada, y con un plazo holgado.
enum PlazosDePrueba {
    /// Plazo de un paso normal frente a un servidor real: sólo corta un servidor colgado de verdad.
    static let pasoReal = 30
    /// Cuánto espera un doble bloqueado a que lo liberen antes de rendirse (segundos).
    static let guardaDeSeguridad: TimeInterval = 20
}
