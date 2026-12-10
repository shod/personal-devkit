---
name: laravel-attention
description: >-
  Laravel stack hints for the shod-speckit attention report: layer globs, generated
  files, test locations and risk signals. Loaded when `.claude-project.json` lists
  `laravel-kit:laravel-attention` in `review.attention.rules`. Not a standalone reviewer.
user-invocable: false
metadata:
  author: shod
  version: "0.1.0"
  category: quality
---

# Laravel attention hints

Format: shod-speckit `attention-report/references/stack-hints-contract.md`.
Stack root: `.claude-project.json` → `paths.backend`, else the folder that holds `artisan`.

## Layers

| Layer | Globs |
|---|---|
| UI | `resources/views/**`, `resources/js/**` |
| API | `routes/**`, `app/Http/Controllers/**`, `app/Http/Requests/**`, `app/Http/Resources/**`, `app/Http/Middleware/**` |
| Domain | `app/Services/**`, `app/Actions/**`, `app/UseCases/**`, `app/Domain/**`, `app/Rules/**` |
| Data | `app/Models/**`, `app/Repositories/**`, `app/DTO*/**`, `app/Enums/**` |
| Schema | `database/migrations/**`, `database/seeders/**` |
| Integrations | `app/Jobs/**`, `app/Listeners/**`, `app/Events/**`, `app/Observers/**`, `app/Notifications/**`, `app/Mail/**`, `app/Console/**` |
| Config | `config/**`, `.env.example`, `composer.json`, `composer.lock`, `docker-compose*.yml`, `Dockerfile*`, `phpstan*.neon`, `pint.json` |
| Tests | `tests/**`, `database/factories/**` |

## Generated files

`bootstrap/cache/**`, `storage/**`, `public/build/**`, `vendor/**`, `_ide_helper*.php`, `storage/api-docs/**`.

## Test locations

`app/<Path>/<Name>.php` → `tests/Unit/<Path>/<Name>Test.php` or `tests/Feature/**/<Name>*Test.php`.
Controllers are usually covered by Feature tests named after the endpoint, not the class: search
`tests/Feature` for the route URI too.

## Risk signals

| Category | Patterns in the diff |
|---|---|
| Data format & schema | `Schema::table`, `->change()`, `dropColumn`, `renameColumn`, `->nullable(` removed, `$casts` changes, enum `case` changes, `JsonResource::toArray` keys, `Cache::remember` keys |
| Payments & money | `Payfort`, `Aps`, `Stripe`, `amount`, `currency`, `round(`, `refund`, `signature`, webhook routes, `merchant_` fields |
| Authentication & authorization | `auth:`, `Sanctum`, `Gate::`, `->can(`, `authorize(`, `Policy`, `withoutMiddleware`, `Route::middleware`, `$except` in `VerifyCsrfToken`, `role`/`permission` (spatie) |
| Security & secrets | `DB::raw`, `whereRaw`, `selectRaw`, `{!! !!}`, `$request->all()` into `create`/`update`, `$guarded = []`, `Storage::` with user paths, `unserialize`, `env(` outside `config/`, `Log::` with request payloads |
| Concurrency & side effects | `ShouldQueue`, `dispatch(`, `$tries`, `retryUntil`, `DB::transaction`, `lockForUpdate`, `Cache::lock`, `afterCommit`, observers `saved`/`updated`, `Schedule`, `Mail::`, `Notification::` |
| Public contracts & compatibility | route removals or renames, `FormRequest::rules` changes, Resource key changes, OpenAPI annotations, HTTP status changes |
| Infra, config & dependencies | `composer.json` require changes, new `config/*.php` keys with `env(`, `.env.example` lines, Dockerfile, CI files |
| Deletions | removed routes, removed `rules()` entries, removed tests, `markTestSkipped`, removed middleware |
