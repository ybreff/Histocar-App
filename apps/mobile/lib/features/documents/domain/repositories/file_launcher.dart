import 'dart:typed_data';

/// Acceso al sistema: guardar un archivo temporal, abrirlo, compartirlo y abrir enlaces. Se
/// reemplaza por un falso en las pruebas.
abstract interface class FileLauncher {
  /// Guarda [bytes] como [name] en la carpeta temporal y devuelve la ruta.
  Future<String> saveTemp(String name, Uint8List bytes);

  /// Abre el archivo con la aplicación del sistema (visor de PDF).
  Future<void> open(String path);

  /// Hoja de compartir del sistema con un archivo.
  Future<void> shareFile(String path, {String? subject, String? text});

  /// Hoja de compartir del sistema con un texto.
  Future<void> shareText(String text, {String? subject});

  /// Abre una URL en la aplicación externa (p. ej. WhatsApp).
  Future<bool> openUrl(String url);
}
