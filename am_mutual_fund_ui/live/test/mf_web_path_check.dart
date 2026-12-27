import '../lib/mf_web_path.dart';

void main() {
  const local = '/systematic?isin=TEST';
  const public = '/app/mutual-funds/systematic?isin=TEST';
  if (MfWebPath.routerLocation(local) != public ||
      MfWebPath.assetBaseLocation(public) != local ||
      MfWebPath.assetBaseLocation('/app/mutual-funds') != '/') {
    throw StateError('MF path conversion must preserve the prefix and query');
  }
}
