/// El canal por el que dos PCs se mandan mensajes durante una partida
/// en línea (docs/specs/rollback.md §2). Lo único que el rollback sabe de
/// la red. Implementaciones: `loopback` (pruebas y simulador de red) y
/// `p2p_webrtc` (WebRTC con dos canales).
///
/// Es de consulta (`drain`), no de eventos: el bucle de 60 Hz pregunta qué
/// llegó al empezar cada cuadro, así el orden es predecible.
abstract interface class RollbackTransport {
  /// Sin garantía de llegada ni de orden (tipo UDP). Para las entradas:
  /// cada paquete repite las que el otro aún no confirmó.
  void sendUnreliable(String message);

  /// Llega siempre y en orden (saludo, inicio, checksums, revancha).
  void sendReliable(String message);

  /// Lo recibido desde la última llamada, en orden de llegada.
  List<String> drain();

  bool get isOpen;

  Future<void> close();
}
