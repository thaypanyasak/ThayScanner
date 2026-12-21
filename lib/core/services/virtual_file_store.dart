import 'dart:typed_data';

/// In-memory byte store used on Web (Chrome preview) for virtual `mem://` paths.
final class VirtualFileStore {
  VirtualFileStore._();

  static final Map<String, Uint8List> _files = <String, Uint8List>{};

  static bool isVirtual(String path) => path.startsWith('mem://');

  static void put(String path, Uint8List bytes) {
    _files[path] = bytes;
  }

  static Uint8List? get(String path) => _files[path];

  static bool exists(String path) => _files.containsKey(path);

  static void remove(String path) {
    _files.remove(path);
  }

  static void removeByPrefix(String prefix) {
    _files.removeWhere((key, _) => key.startsWith(prefix));
  }
}
