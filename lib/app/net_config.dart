import '../netcode/p2p_webrtc/firestore_rest_signaling.dart';
import '../netcode/p2p_webrtc/signaling_service.dart';

/// Señalización P2P (docs/specs/rollback.md §6). Por ahora usa el mismo
/// proyecto de Firebase que Ecos del Tiempo (solo arma la conexión; el
/// juego viaja directo entre las PCs). La clave web de Firebase no es
/// secreta: las reglas de `firestore.rules` limitan lo que se puede hacer.
const firestoreProjectId = 'echos-del-tiempo';
const firestoreApiKey = 'AIzaSyAGLze3NZzAgeK-Ihp3Li9ReLH7wv_04UY';

SignalingService createSignaling() =>
    FirestoreRestSignaling(projectId: firestoreProjectId, apiKey: firestoreApiKey);
