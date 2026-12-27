abstract final class MfWebPath {
  static const prefix = '/app/mutual-funds';
  static const assetBase = '$prefix/';

  static String routerLocation(String location) => '$prefix$location';

  static String assetBaseLocation(String location) {
    if (location != prefix &&
        !location.startsWith(assetBase) &&
        !location.startsWith('$prefix?')) {
      return location;
    }
    final relative = location.substring(prefix.length);
    return relative.startsWith('/') ? relative : '/$relative';
  }
}
