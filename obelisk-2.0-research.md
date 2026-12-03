# Obelisk 2.0 migration research for obelisk-systemd

Research-only report. Primary sources: official Obelisk repository (`obsidiansystems/obelisk`) at tag
**v2.0.0.0** (commit `313f684b9288094beb0e6b99489fae8f70f1f8ad`, released **2026-10-10**, verified via
GitHub API) and tag **v1.3.0.0** (`58c04270d606c061e7ffd2f16345e0f451eba600`) for the pre-2.0 baseline.
Upstream `obsidiansystems/obelisk-systemd` `master` is at `473e59016b9c` (2026-02-20) and predates the
v2.0.0.0 release; this repo matches it.

Key sources (all under tag `v2.0.0.0` unless noted):

- Migration guide: <https://github.com/obsidiansystems/obelisk/blob/v2.0.0.0/docs/migrating-to-v2.md>
- ChangeLog (v2.0.0.0 section): <https://github.com/obsidiansystems/obelisk/blob/v2.0.0.0/ChangeLog.md>
- NixOS server module: <https://github.com/obsidiansystems/obelisk/blob/v2.0.0.0/nix/server.nix>
- Nix library (`mkServerExe`, `backendExe`): <https://github.com/obsidiansystems/obelisk/blob/v2.0.0.0/nix/lib.nix>
- Module option reference: <https://github.com/obsidiansystems/obelisk/blob/v2.0.0.0/docs/module.md>
- Plain-cabal/backend CLI docs: <https://github.com/obsidiansystems/obelisk/blob/v2.0.0.0/docs/cabal.md>
- Release page: <https://github.com/obsidiansystems/obelisk/releases/tag/v2.0.0.0>

## 1. What v2.0.0.0 changed (authoritative summary)

v2 is a breaking rewrite; the ChangeLog states "v1 projects do not build against v2 unchanged" and the
migration guide says there is **no automated upgrade path**. Projects needing the v1 stack must stay
pinned to `v1.3.0.0`.

- **GHC 8.10 → 9.14** (nixpkgs driver defaults to GHC 9.12; `compiler.name` overrides both).
- **Frontend GHCJS → WASM by default** (`wasm32-unknown-wasi`); GHCJS still available via
  `obelisk.frontend.target = "js"`.
- **Build system reflex-platform → nix-haskell** (haskell.nix / nixpkgs drivers). The
  `reflex-platform` pin and flake input are gone (ChangeLog, "Two nix-haskell drivers").
- **`ob` CLI removed.** Replaced by shell scripts: `ob-run`, `ob-repl`, `ob-watch`, `ob-hoogle`,
  `ob-init`, `ob-deploy` (ChangeLog, "Development tools"; migration guide command table).
- **Managed `ob deploy` removed.** Deployment is bring-your-own: obelisk's own NixOS module
  `services.obelisk` (`nix/server.nix`), an OCI `containerImage` output, or the thin `ob-deploy`
  SSH-closure helper.
- **Mobile:** native iOS/Android pipeline removed; CapacitorJS is the path (`docs/mobile.md`).
- **Nix builds are Linux-only**; only `x86_64-linux` and `aarch64-linux` are tested/served by caches.
  v1's macOS (`aarch64-darwin`) support and the iOS toolchain are gone (migration guide, "Breaking
  changes").

## 2. Exact replacements for pre-2.0 assumptions

### 2.1 Executable names and arguments

| Pre-2.0 assumption (this repo) | v2 status | Evidence |
|---|---|---|
| Deployment dir contains a top-level `backend` binary (`system/default.nix:129` `exec ./backend --port=…`; `user/default.nix` `ExecStart = "%S/${k}/backend --port=…"`; v1 `default.nix` `ln -s '${exeBackend}'/bin/* $out/`) | **Unchanged.** `backendExe = { haskell-nix = proj: proj.hsPkgs.backend.components.exes.backend; nixpkgs = proj: proj.packages.backend; }` (`nix/lib.nix:69-72`), and `mkServerExe` does `ln -s ${exe}/bin/* $out/` (`nix/lib.nix:266-292`). | <https://github.com/obsidiansystems/obelisk/blob/v2.0.0.0/nix/lib.nix> |
| Backend takes `--port=<n>` | **Unchanged.** The backend uses Snap's `commandLineConfig defaultConfig` (`lib/backend/src/Obelisk/Backend.hs:207`); Snap's CLI flag is `--port=…`, default 8000. `docs/cabal.md:63-67`: "cabal run backend -- --port=8123 … The port comes from Snap's `commandLineConfig` (default 8000)". | <https://github.com/obsidiansystems/obelisk/blob/v2.0.0.0/docs/cabal.md> |
| Backend reads `config/` relative to working directory, assets via Cabal `Paths_<pkg>` (`backend_datadir`) | **Unchanged** for the flat `serverExe` layout. `docs/cabal.md:69,165-171`: "Run from the project root: the backend reads `config/` relative to its …" and "A minimal systemd unit is just `ExecStart=/srv/myapp/backend --port=8000` with `WorkingDirectory=/srv/myapp` and `Environment=backend_datadir=/srv/myapp`." | <https://github.com/obsidiansystems/obelisk/blob/v2.0.0.0/docs/cabal.md> |
| v1 `serverExe` layout: `backend` + `static.assets` + `frontend.jsexe`-derived `*.assets` (v1 `default.nix:211-230`) | Same flat layout, naming preserved by `mkServerExe`: `backend`, `static.assets`, `frontend.jsexe.assets`, plus a baked `config/{common,frontend}` when `obelisk.config.path` is set (`nix/lib.nix:266-292`). Backend "probes both the unprocessed and the processed (content-addressed) asset layouts" (migration guide, GhcjsAppUrls note). | `nix/lib.nix` + migration guide |

**Conclusion for the systemd wrappers:** the backend and asset contract this repo depends on — a
directory with a `backend` binary plus assets, run with `--port=` from its working directory — is the
layout v2's `mkServerExe` produces. However, the bundled `config/` directory requires a small wrapper
change when `configSource` is used; see the integration-test correction in section 2.3.

### 2.2 What consumers must change: the Nix attribute path (this is the real break)

The **only** hard break for this repo's consumers is how they obtain the deployment directory. The v1
project was a reflex-platform app whose `default.nix` exposed `exe` (a `serverExe`-style flat dir; v1
`default.nix:132-185,211-230`). This repo's option docs and examples still describe that:

- `common/default.nix`: `obelisk` option — "usually the 'exe' attribute of the obelisk app",
  example `(import /path/to/obeliskapp {}).exe`
- `system/default.nix:80` / `user/default.nix` example: `obelisk = (import /path/to/myapp {}).exe;`

**v2 replacement** (migration guide, "NixOS host" and "obelisk-systemd" sections):

```nix
let app = import ./path/to/my-app { system = "x86_64-linux"; };
in obelisks."my-app" = {
  obelisk = app.haskell-nix.serverExe.wasm;   # or .js; or app.nixpkgs.serverExe.js
  ...
};
```

- A v2 project import returns `{ haskell-nix, nixpkgs, config, pkgs, serverModule }`, with `exe`,
  `serverExe`, `containerImage`, `server`, `shell` **under each driver namespace** — the top-level
  `.exe` attribute no longer exists (ChangeLog, "Two nix-haskell drivers"; migration guide "Build
  commands": `nix-build -A haskell-nix.serverExe.wasm`).
- `serverExe.wasm` is the default target under the haskell-nix driver; under the nixpkgs driver the
  default frontend target is `js` (ChangeLog: "obelisk.frontend.target still defaults to `js` under it").
- **Actionable doc fix for this repo:** update `common/default.nix`'s option description/example and the
  README/module-options examples from `.exe` to `.haskell-nix.serverExe.wasm`. No wrapper-implementation
  change is required by this (option type stays `lib.types.package`).

### 2.3 Config handling

- **`config/common/route` is no longer required.** v1's `ob run` refused to start without it and
  `ob deploy --route` wrote it; in v2 "nothing reads a `common/route` path", routing is relative, and a
  missing `config/` yields an empty config map, no error (migration guide, "Configuration and
  `common/route`"). Apps needing absolute URLs keep the file and read it via `getTextConfig "common/route"`.
- **Public vs secret config:** `getPublicConfigs` still exposes only `common/` and `frontend/` to the
  page. The new `obelisk.config.path` option bakes only those subtrees into `serverExe` (implemented in
  `mkServerExe`: `cp -RL ${configPath + "/common"} $out/config/common` etc., `nix/lib.nix:266-292`;
  option reference `docs/module.md` "obelisk.config.path"). `backend/` secrets never enter the store.
- **Runtime config via `configSource` (this repo's mechanism) remains valid and is the authoritative
  supply path for secrets:** the migration guide's deployment section says "Supply secrets at runtime
  (env, or obelisk-systemd's `configSource`, which is authoritative; see the deployment section)", and
  its obelisk-systemd example uses `configSource = "/var/lib/my-app/config";`.
- The v1 mechanism `Obelisk.Configs` (`getConfig`/`getTextConfig`) is unchanged; silent behavior change:
  `Obelisk.ExecutableConfig.Lookup.getConfigs` is `IO` on the server but `JSM` on the js/wasm frontend
  (migration guide, "Silent behavior changes").

**Integration-test correction:** `configSource` remains the right runtime configuration mechanism, but
the original asset-linking implementation is not compatible with a `serverExe` that bundles `config/`.
The system service failed with `ln: ./config: cannot overwrite directory`. Both modules must exclude the
bundle's `config` entry when linking assets, then install the authoritative runtime config separately.

### 2.4 Backend/frontend process startup

- v1 `ob run` served dev via ghcid + jsaddle-warp with in-process reload; v2's `ob-run` is
  watch-and-rebuild (`cabal run backend` + inotifywait) — it relinks and restarts per change, a
  regression the guide flags as the flagship post-2.0 follow-up (migration guide command table).
- Dev TLS and `config/common/route` handling in `ob run` are gone; pass Snap's `--port` after `--` and
  put a reverse proxy (caddy/nginx) in front for https (migration guide).
- Production startup is unchanged in shape: Snap server, `httpServe`, backend binary + data dirs
  (`lib/backend/src/Obelisk/Backend.hs`, `runSnapWithCommandLineArgs`). v1's asset-symlinking systemd
  script pattern is reproduced verbatim in v2's `nix/server.nix` (see 2.1).
- New backend internals (transparent to wrappers but relevant to app authors): `BackendConfig` gained
  `_backendConfig_frontendGhcjsAssets`; `_backendConfig_ghcjsWidgets` now receives a `GhcjsAppUrls`
  record (`all.js` URL + optional `frontend.wasm` URL) instead of a bare URL; "GHCJS" names govern WASM
  too (`all.js` on WASM is a bootstrap shim fetching `frontend.wasm`) (migration guide "Breaking
  changes" / "Silent behavior changes"; ChangeLog "Backend").

### 2.5 Nix API changes (for this repo's docs and consumer examples)

- **Project definition changed** from a reflex-platform `obelisk` import to a `project.nix` module over
  obelisk's `nix/module.nix` (migration guide "What changed at a glance"). New options
  (`docs/module.md`): `obelisk.static.{path,compress,compressed}`, `obelisk.config.path`,
  `obelisk.driver` (`"haskell-nix"` default / `"nixpkgs"`), `obelisk.frontend.target` (`"wasm"`
  default / `"js"`), `obelisk.frontend.{js,wasm}.*` pipelines.
- **Static assets are now a build derivation**: `static/default.nix` + `static/generate` /
  `obelisk.static.path = ./static/src`; `Obelisk.Generated.Static` is regenerated by Setup.hs hooks
  (`obelisk-setup` package) or `obelisk-asset-manifest-generate --module-only` under nix — not by a
  live `ob run` watcher (migration guide "Static assets"; ChangeLog "Static asset generation").
  Migration: move v1 `static/` files under `static/src/`.
- **Git submodules:** obelisk's deps are shallow submodules under `deps/`; clone with
  `--recurse-submodules`, import as flake with `?submodules=1`, or `fetchSubmodules = true` (migration
  guide).
- **`cabal-version: 3.4`** and stricter warnings (incomplete patterns/partial fields are errors;
  `-f strict` adds `-Werror`); GHC 9.14 conditional blocks are appended from obelisk's
  `lib/cabal.project.config`, so projects don't copy them (migration guide "Breaking changes").
- **Re-scaffold required** — no in-place upgrade: new `frontend/js` and `frontend/wasm` wrapper
  packages, `frontend/app/Main.hs` (was `src-bin/main.hs`) with a `foreign export javascript "hs_start"`
  entry and reactor link flags, `static/generated[/custom]`, `project.nix`/`flake.nix`, `deps/obelisk`
  (migration guide "Breaking changes").
- Dependency pins named in the ChangeLog's Unreleased section (haskell.nix `e39eab3`, nixpkgs `7dcdd87`,
  nixos-26.05) are **post-2.0.0.0** and should not be cited as v2.0.0.0 pins. `[UNCERTAINTY: exact pins
  inside tag v2.0.0.0 not verified; they live in nix-haskell's `pins/` submodules.]`

### 2.6 Positioning vs obelisk's own v2 `services.obelisk` module

Obelisk v2 ships a single-app NixOS module (`services.obelisk`, `nix/server.nix`) with nginx reverse
proxy + WebSocket support, ACME, systemd service, firewall, redirects. This repo remains the
multi-app / user-level (home-manager) path and is explicitly endorsed by the migration guide's
"obelisk-systemd (multiple apps / home-manager)" section (quoted in 2.1). Options of obelisk's module
for comparison (`nix/server.nix:19-80`): `exe`, `name`, `user`, `group`, `routeHost`, `enableHttps`,
`adminEmail`, `acmeAcceptTerms`, `internalPort` (default 8000), `backendArgs`, `baseUrl`,
`redirectHosts`, `configHash`. Note its service uses `KillMode = "process"` and no config symlink
(config comes from `serverExe/config` or env), while this repo uses `KillMode = "control-group"` plus a
runtime `config/` symlink — both are consistent with the backend's runtime contract.

## 3. Findings for the migration of this repository (no implementation edits made)

1. **Runtime startup is compatible after separating bundled and runtime config.** Binary name
   (`backend`), flag (`--port=`), and asset layout match v2's `mkServerExe`. Asset linking must skip the
   bundle's `config/` entry to avoid colliding with `configSource`.
2. **Docs/examples are the pre-2.0 debt.** Replace `(import myapp {}).exe` with
   `(import myapp { system = "x86_64-linux"; }).haskell-nix.serverExe.wasm` in `common/default.nix`
   (option description + example), `system/default.nix:80`, `user/default.nix` example, README, and
   `module-options.md`. Consider documenting `app.nixpkgs.serverExe.js` as the nixpkgs-driver
   alternative.
3. **`configSource` semantics survive** and are the endorsed secret-supply path; `common/route` is now
   optional (apps that need it read it as a config, not the harness).
4. **Consumers' projects must be re-scaffolded to v2** (new layout, GHC 9.14, wasm default); nothing in
   this repo can ease that, but the README should link
   <https://github.com/obsidiansystems/obelisk/blob/v2.0.0.0/docs/migrating-to-v2.md>.
5. **Platform note for docs:** nix builds of v2 apps are Linux-only (x86_64-linux/aarch64-linux tested);
   home-manager users on macOS hosts cannot build v2 apps with nix until macOS support returns
   (tracked upstream as a post-2.0 follow-up).

## 4. Uncertainties

- Precedence between `serverExe`'s baked `config/` and a runtime `config/` directory in the working
  directory: stated as "configSource … is authoritative" in the migration guide, but I did not read the
  backend config-resolution code to confirm the mechanism.
- Exact dependency pins inside tag `v2.0.0.0` (haskell.nix, nixpkgs revisions) were not extracted; the
  revisions I found belong to the later Unreleased section.
- Whether `serverExe` exposes additional targets beyond `.wasm`/`.js` (options only define those two).
