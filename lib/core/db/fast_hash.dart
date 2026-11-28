/// Deterministic 64-bit FNV-1a hash used as the Isar [Id] for new collections.
/// Unlike `String.hashCode` it is specified, stable across platforms and has
/// a large enough space that collisions are practically impossible.
int fastHash(String s) {
  var h = 0xcbf29ce484222325;
  for (var i = 0; i < s.length; i++) {
    final c = s.codeUnitAt(i);
    h ^= c >> 8;
    h *= 0x100000001b3;
    h ^= c & 0xFF;
    h *= 0x100000001b3;
  }
  return h;
}
