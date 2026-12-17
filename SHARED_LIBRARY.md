# Shared Flutter library contract

The `am_*` packages in this repo (`am_design_system`, `am_common`, `am_auth_ui`, `am_user_ui`, `am_library`, ...)
are the common library for every AM Flutter app. Consumers (qa-portal-ui first, then the rest) depend on them by
path from a checkout of this repo, so they must all build with the same toolchain.

## Single source of truth

- `.flutter-version` — the Flutter SDK every consumer builds with.
- The central pipeline (`am-pipelines/.github/workflows/central-build-publish-contabo.yml`) reads this file from
  `portal_repo`/`portal_ref`, so a consumer needs no version setting of its own. An explicit
  `portal_flutter_version` input overrides it for one caller.
- Local development should use the same version (`flutter --version`).

## Why it is pinned

Flutter 3.50.x pins `matcher 0.12.20` and `test_api 0.7.14`, which forces `analyzer >=13`. `freezed 3.x`
(used by `am_auth_ui`, `am_common`, `am_design_system`) needs a lower analyzer, so `flutter pub get` cannot solve
and the portal image build fails. Package `pubspec.lock` files are gitignored here, so an unpinned `stable`
channel changes resolution without any code change.

## Changing the version

1. Change `.flutter-version` in a PR to this repo.
2. In a clean checkout, run `flutter pub get` and `dart run build_runner build --delete-conflicting-outputs` in
   `am_common`, `am_design_system` and `am_auth_ui`; all must pass.
3. Merge. Consumers pick it up on their next build. Moving past 3.50 needs `freezed` and `riverpod_annotation`
   upgraded to the 4.x line first.
