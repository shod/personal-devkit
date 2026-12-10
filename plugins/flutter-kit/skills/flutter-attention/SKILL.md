---
name: flutter-attention
description: >-
  Flutter stack hints for the shod-speckit attention report: layer globs, generated
  files, test locations and risk signals. Loaded when `.claude-project.json` lists
  `flutter-kit:flutter-attention` in `review.attention.rules`. Not a standalone reviewer.
user-invocable: false
metadata:
  author: shod
  version: "0.1.0"
  category: quality
---

# Flutter attention hints

Format: shod-speckit `attention-report/references/stack-hints-contract.md`.
Stack root: `.claude-project.json` → `paths.mobile`, else the folder that holds `pubspec.yaml`.

## Layers

| Layer | Globs |
|---|---|
| UI | `lib/**/presentation/**`, `lib/**/screens/**`, `lib/**/widgets/**`, `lib/**/pages/**` |
| API | `lib/**/api/**`, `lib/**/remote/**`, `lib/**/*_client.dart` |
| Domain | `lib/**/domain/**`, `lib/**/application/**`, `lib/**/*_notifier.dart`, `lib/**/*_provider.dart`, `lib/**/*_bloc.dart`, `lib/**/*_cubit.dart` |
| Data | `lib/**/data/**`, `lib/**/repositories/**`, `lib/**/models/**`, `lib/**/dto/**` |
| Schema | `lib/**/database/**`, `lib/**/*_table.dart`, `lib/**/migrations/**`, local storage keys |
| Integrations | `lib/**/platform/**`, `android/app/src/main/**`, `ios/Runner/**`, push, deep links, billing |
| Config | `pubspec.yaml`, `pubspec.lock`, `android/**/*.gradle*`, `ios/Podfile*`, `ios/**/Info.plist`, `android/**/AndroidManifest.xml`, `analysis_options.yaml`, flavors, CI files |
| Tests | `test/**`, `integration_test/**`, `patrol_test/**` |

## Generated files

`**/*.g.dart`, `**/*.freezed.dart`, `**/*.gr.dart`, `**/*.mocks.dart`, `lib/generated/**`, `build/**`, `.dart_tool/**`.
A change in a generated file is evidence only through its source file.

## Test locations

`lib/<path>/<name>.dart` → `test/<path>/<name>_test.dart`. Flows: `integration_test/**`, `patrol_test/**`.

## Risk signals

| Category | Patterns in the diff |
|---|---|
| Data format & schema | `fromJson`/`toJson` field changes, `@JsonKey`, enum values, DB schema version, `SharedPreferences`/secure storage keys, cache formats |
| Payments & money | `in_app_purchase`, Adapty, RevenueCat, store product IDs, prices, currency formatting, receipt validation |
| Authentication & authorization | token storage, refresh logic, `Authorization` headers, interceptors, logout/session expiry, biometric auth |
| Security & secrets | API keys in code, `flutter_secure_storage` → plain storage, logging tokens or personal data, `badCertificateCallback`, WebView JS bridges |
| Concurrency & side effects | streams/SSE, `Isolate`, background tasks, retries, push handlers, analytics events |
| Public contracts & compatibility | API request/response models vs backend, deep link routes, min OS version, old app versions against a new API |
| Infra, config & dependencies | `pubspec.yaml` dependency or SDK constraint changes, Gradle/Podfile, permissions in manifests and `Info.plist`, flavors, signing |
| Deletions | removed screens or routes, removed tests, removed validation in forms |
