# Operations & Infrastructure Document — Alexandria UI

## 1. Introduction

### 1.1 Purpose

This document captures **cross-cutting platform concerns** for **Alexandria
UI** that fall outside the business domain modeled in the
[Vision Document](Vision%20Document.md),
[System Requirements Document](System%20Requirements%20Document.md), and
[Use Case Specification Document](Use%20Case%20Specification%20Document.md).

These are functional capabilities of the *platform* rather than the domain, so
they are documented here to keep the domain documents focused while still
tracking the work formally. The specific technologies and versions this platform
is built on are defined once in the
[Technology Stack Document](Technology%20Stack%20Document.md) and referenced from
here rather than duplicated.

### 1.2 Scope

- The technical foundation: solution architecture, repository layout, and the
  scaffolding every use case is built on.
- Loading and initializing the Alexandria core, and verifying it at startup.
- Configuration: what is configurable, and how it is supplied.
- Logging: what is recorded, where, and what is never recorded.
- Environments: how development, test, and release differ.
- Build and delivery: the pipeline and the packages it produces.
- Updates: the one network request the application makes of its own, the
  pending-update record it leaves, and the checksums a release publishes.

---

## 2. Technical Foundation

### 2.1 Overview

Alexandria UI is a single Flutter application with no server component. Its
foundation is a feature-first source tree over four layers, a provider graph that
is the single composition root, a generated binding layer over the Alexandria
core's C ABI, and the cross-cutting services — theme, localization, failure
mapping, logging, and local settings — that every feature consumes.

The foundation exists to make the use cases small. When it is in place, adding a
use case means adding a folder under `features/`, binding its gateway in the
provider graph, and registering any viewer it introduces. It should never mean
touching the shell, the bindings, or the error model.

### 2.2 Solution Architecture

```mermaid
graph TD
    subgraph Presentation
        SHELL[Shell<br/>navigation, breakpoints]
        SCREENS[Feature screens<br/>and components]
        VIEWERS[Viewer registry<br/>players, readers, renderers]
    end

    subgraph Application
        VM[View models<br/>and state notifiers]
        DI[Provider graph<br/>composition root]
    end

    subgraph Domain
        MODELS[Projections and<br/>application-owned entities]
        PORTS[Gateway interfaces]
        FAIL[Typed failure model]
    end

    subgraph Data
        BIND[Generated FFI bindings]
        GW[Gateway implementations]
        FS[Filesystem reader]
        PREFS[Settings store]
        LOG[Logger]
    end

    subgraph Native
        CORE[alexandria_ffi<br/>shared library]
    end

    SHELL --> SCREENS
    SCREENS --> VIEWERS
    SCREENS --> VM
    VIEWERS --> VM
    VM --> PORTS
    VM --> MODELS
    VM --> FAIL
    DI --> GW
    DI --> VM
    GW -.implements.-> PORTS
    FS -.implements.-> PORTS
    PREFS -.implements.-> PORTS
    GW --> BIND
    GW --> FAIL
    BIND --> CORE
    LOG --- GW
```

The dependency rule the analyzer enforces: **Presentation and Application may not
import from Data.** They reach it only through the interfaces in Domain, bound in
the provider graph. Domain imports nothing outward at all.

### 2.3 Repository Layout

```txt
alexandria-ui/
├── README.md
├── LICENSE
├── analysis_options.yaml          layering and lint rules
├── pubspec.yaml
├── pubspec.lock                   committed; the real version pin
├── ffigen.yaml                    binding generation from the core's header.h
├── docs/
│   ├── initial/
│   └── requirements/
├── lib/
│   ├── main.dart                  entry point and bootstrap
│   ├── core/
│   │   ├── bindings/              generated FFI bindings (not hand-edited)
│   │   ├── di/                    the provider graph
│   │   ├── failures/              the typed failure model and its mapping
│   │   ├── l10n/                  ARB files and generated delegates
│   │   ├── logging/
│   │   ├── settings/              local settings store
│   │   └── theme/                 light and dark themes, breakpoints
│   └── features/
│       ├── indexing/
│       ├── libraries/
│       ├── catalog/
│       ├── editing/
│       ├── playback/
│       ├── viewers/
│       ├── organization/
│       ├── tracking/
│       ├── lifecycle/
│       ├── shell/
│       └── updates/
├── native/                        the core's shared library per platform
├── third_party/webview_cef/       the page engine's plugin, vendored and patched
│                                  (FORK.md says what changed and why)
├── test/
├── integration_test/
├── windows/
├── linux/
├── ci/                            the scripts of the Jenkins checks and of the release build
├── yggdrasil.yml                  what Jenkins checks and releases
└── .github/workflows/             the Windows jobs, which stay on GitHub Actions
```

Each folder under `features/` holds `domain/`, `application/`, `data/`, and
`presentation/`.

### 2.4 Platform Requirements

| ID | Requirement |
| --- | --- |
| IR-01 | The solution shall be a Flutter application with the Windows and Linux desktop targets enabled and no other target configured. |
| IR-02 | The solution shall organize source code feature-first over the four layers, and shall enforce the dependency rule — Presentation and Application never importing Data — through analyzer rules that fail the build. |
| IR-03 | The solution shall generate its Alexandria core bindings from the core's published C header, shall commit the generated output, and shall never hand-edit it. |
| IR-04 | The solution shall bundle the Alexandria core's shared library for each target platform and load it at startup from a path resolved relative to the installed application. |
| IR-05 | The solution shall initialize the core with a database path in the per-platform application-support directory, creating the directory when absent. |
| IR-06 | The solution shall verify at startup that the loaded core reports a healthy status and a version the application supports — `>=0.7.0 <0.8.0`, since core 0.7 removed authentication and the token from every call, so an older core, which still expects one, cannot be called correctly and is refused — and shall present a readable failure with a retry when it does not. |
| IR-07 | The solution shall expose a single composition root through which every gateway interface is bound to its implementation, and which a test can override wholesale. |
| IR-08 | The solution shall define one typed failure model, mapping every status code the core can return to exactly one failure and every failure to exactly one localized message. |
| IR-09 | The solution shall free every string returned across the FFI boundary, including on failure paths, and shall run every core call off the interface thread. |
| IR-10 | The solution shall provide light and dark themes and the responsive breakpoints, as the single source of colors and typography for every screen, with spacing, corner radii and sizes taken from the design system's tokens. |
| IR-11 | The solution shall provide the localization infrastructure for `pt-BR` and `en`, and shall fail the build when a key is missing from either. |
| IR-12 | The solution shall provide the local settings store, holding no catalog data. |
| IR-13 | The solution shall write a rolling local log file in release builds, containing no file content. |
| IR-14 | The solution shall provide the three test suites, the shared fakes, and the fixture-library and temporary-database helpers the Testing Specification requires. |
| IR-15 | The solution shall run analysis, the unit and widget suite, and the integration suite on both target platforms in continuous integration, and shall fail on any analyzer warning. |
| IR-16 | The solution shall produce, from the same pipeline, an MSIX package and an installer executable for Windows and an AppImage, a `.deb`, and a Flatpak for Linux, each bundling the core's shared library. |

---

## 3. Configuration

The application is configured for the machine it runs on, not for a deployment
environment. There is no server, no connection string, and no secret to inject.

| Concern | Mechanism | Notes |
| --- | --- | --- |
| Catalog database path | Application-support directory, overridable by a `--dart-define` at build time and by an environment variable at run time | Development and integration tests point it at a temporary directory so no run touches a real catalog. |
| Alexandria core library path | Resolved relative to the installed application, overridable by an environment variable | The override exists for development against a locally built core. |
| Core configuration | The core's own configuration mechanism, which it loads itself | The application does not parse or duplicate the core's configuration; it passes the database path and lets the core resolve the rest, so a setting means the same thing on both sides. |
| Log level | `--dart-define` at build time | Verbose in development, informational in release. |
| Log file location | Application-support directory | See §4. |
| Owner preferences — theme, language, how a library's folder is drawn (layout, type filter, and sort, as `libraryView`), window geometry, the startup re-check, the update check and a skipped version | The local settings store | Owner-facing state, changed in the interface, never in a config file. The update check is `settings.checksForUpdates` (on unless set to `false`) and the skipped version `updates.skippedVersion`. |
| Releases URL | `ALEXANDRIA_RELEASES_URL`, a `--dart-define` at build time | Defaults to `https://api.github.com/repos/artur-rios/alexandria-ui/releases/latest`. The override exists so that tests can point the update check elsewhere. |
| The core's thumbnail cache | Set to a directory beside the catalog, through `ALEXANDRIA_PLAYBACK_THUMBNAIL_CACHE_DIR`, before the core is initialized | The setting defaults to a path relative to the process's working directory, which for an installed application is wherever the desktop started it — a directory this application does not own and often cannot write to. The catalog's own directory is the one it does. |

No secret is ever written into this document, into the repository, or into a
build argument. Since core 0.7 the product has no credential at all: there is
no password, no account, and no session.

---

## 4. Logging & Monitoring

There is no aggregator and no telemetry: this is a local application, and nothing
it records leaves the machine. Nothing about the owner or their library is
sent anywhere. The one request the application sends of its own is the update
check (§5.4), and it carries none of what is logged.

| Concern | Approach |
| --- | --- |
| Format | Structured records — timestamp, level, feature, message, and context fields. |
| Destination in development | The console. |
| Destination in release | A rolling file in the application-support directory, capped in size and count so it cannot grow without bound. |
| Levels used | `severe` for a failure the owner sees, `warning` for a recovered failure, `info` for lifecycle events — startup, core initialization, index run started and settled — and `fine` for diagnostic detail in development only. |
| Never logged | File contents and the personal contents of metadata fields. A file is identified in a log by its UUID, not by its path or name. |
| Failure records | Every failure presented to the owner is logged once, with the core's status code, so a report can be traced without the owner reading a code on screen. |

Monitoring, in a local desktop application, means the startup health check in §5
and the log file. There is nothing to scrape and no uptime to observe.

---

## 5. Core Availability & Startup Checks

The application has no runtime endpoint to probe — it is not a service. Its
equivalent is the **startup verification of the Alexandria core**, which is the
one point where the application can discover that its only dependency is not
usable, and must say so rather than crashing.

### 5.1 Startup sequence

| Order | Step | Failure behavior |
| --- | --- | --- |
| 1 | Resolve and load the core's shared library | Present "the Alexandria core could not be loaded", with the path attempted and a retry. |
| 2 | Resolve the application-support directory and the database path | Present the directory that could not be created, with a retry. |
| 3 | Load the local settings and apply the theme and language | Fall back to system theme and language — and, for the core's own configuration below, to the shipped defaults — and report that preferences could not be read. |
| 4 | Read the core's version and health status | Present an incompatible-version or unhealthy-core message, with a retry. |
| 5 | Initialize the core against the database path | Present the core's reported reason, with a retry. |
| 6 | Startup is ready: present the shell, on home, and begin the application's activities — the catalog, indexing (the startup re-check), the editor, and playback | An activity that fails to begin is logged; it never fails startup. |
| 7 | Read the pending-update record and check for updates in the background (§5.4) | Never blocks or fails startup: a failed check is logged and nothing is shown. |

The settings are read **before** the core is initialized, and that order is
load-bearing rather than incidental. The core reads its own configuration
exactly once, at `alexandria_index_init`, so whatever this application passes it
— the database path and the thumbnail cache directory — has to be resolved
first. No owner preference reconfigures the core any longer, so nothing needs
the core to be initialized a second time while the application runs.

The version and health are read **before** the core is initialized, and that
order is load-bearing too. Initializing is what creates and migrates the
catalog. A core outside the supported range that got that far would already
have rewritten the owner's database by the time it was refused — a newer one
migrating it past what the supported core can open, an older one failing on a
schema it does not know and reporting that instead of its version. Both
answers are available before initialization, so nothing is risked to get them.

### 5.2 Health contract

The core reports its health as a status code and its version as a string. The
application treats them as follows:

| Condition | Application state |
| --- | --- |
| Health status is the success code and the version is supported | Startup proceeds. |
| Health status is any other code | `CoreUnavailable`, with the code mapped to a readable message and a retry. |
| The version is outside the supported range | `CoreUnavailable`, stating the version found and the version required. |
| The library cannot be loaded at all | `CoreUnavailable`, stating the path that was attempted. |

`CoreUnavailable` is a first-class application state, not an error dialog over a
broken window: no catalog call is attempted from it, and the retry re-runs the
sequence from step 1.

### 5.3 Relationship to the domain use cases

The startup sequence is not a use case — it has no owner-initiated flow. Its
owner-visible outcomes are specified where the owner meets them: the
core-unavailable state and its retry in
[UC-38 AF-04](Use%20Case%20Specification%20Document.md), and the shell it ends
at in UC-38's main flow. It used to branch between sign-up and login (UC-01,
UC-02) and hold the catalog back behind the recovery codes (UC-40); core 0.7
removed authentication, and those steps with it. The sequence itself is
platform work, tracked by `IR-04` through `IR-06`.

### 5.4 The update check

The update check is the one network call the application makes of its own. It
is specified in [System Requirements §3.11](System%20Requirements%20Document.md)
and [UC-51](Use%20Case%20Specification%20Document.md); this section records
what it puts on the wire and on disk.

| Concern | Behavior |
| --- | --- |
| When | Once per application start, when startup reaches ready, unawaited — and again only when the owner chooses "Check now" in Preferences. Never periodically while the application runs. |
| Which builds | Release builds only. Debug and profile builds never check. The Flatpak never checks: it has no network permission, and its Preferences hide the setting. |
| Switch | "Check for updates at startup", on by default, stored as `settings.checksForUpdates`. Off means no request at startup. |
| Request | `GET https://api.github.com/repos/artur-rios/alexandria-ui/releases/latest` — GitHub's public API, read without a token. It answers the latest release, leaving out pre-releases and drafts. |
| What is sent | The request and two headers: `Accept: application/vnd.github+json` and `User-Agent: Alexandria/<version>`. Nothing about the owner, the machine, or the library; nothing beyond what any HTTPS request carries (the IP address). |
| Timeout | 10 seconds. |
| Failure | Offline, timed out, rate-limited, a server error, or an unreadable answer: logged, and nothing shown at startup. "Check now" says "Couldn't check for updates". |
| Rate | GitHub allows 60 unauthenticated reads an hour per IP address, far more than one per start. |
| Downloads | Only after the owner chooses Update now: the release's package for this installation and its checksums file, from the URLs the release lists, into a fresh temporary folder that is deleted when the download is cancelled, fails, or does not verify. |

**The pending-update record.** Before it closes to install an update, the
application writes `update-pending.json` in the application-support directory,
holding `{from, to, at}`: the running version, the version being installed, and
when. At the next start it reads the record and deletes it. Running `to` (or
newer) means the update took. Still running an older version means it did not,
and the owner is told "The update to <to> did not complete", with a link to the
release page. An unreadable record is deleted and ignored.

**Installing.** The application starts the release's own installer, detached,
and exits. On Windows that is the setup run with
`/SILENT /SUPPRESSMSGBOXES /NORESTART /UPDATE /DIR="<install folder>"`. On Linux
it is a small `sh` helper written beside the download, which waits for the
application to exit, runs the installer with `--yes --prefix <prefix>` or
replaces the AppImage by writing the new file beside it and renaming it over the
old one, starts the application again — the old one when the install failed —
and deletes the temporary folder. The installers stage the new version and swap
in only their own files, so a failed update leaves the old version working.

---

## 6. Environments

| Environment | Purpose | Differences |
| --- | --- | --- |
| **Development** | Building and debugging on a maintainer's machine | Verbose logging to console; the core library and database paths overridable to a locally built core and a scratch database; hot reload available. |
| **Test — unit and widget** | The fast suite, run on every change | No native library loaded at all; every gateway faked; the settings store in memory; a temporary directory for anything that must exist on disk. |
| **Test — integration** | Verifying the real FFI boundary | The real core, a temporary SQLite database, and a generated fixture library folder, all created per run and removed afterwards. Never a real library folder. |
| **Release** | The packaged application the owner installs | Informational logging to the rolling file; the bundled core library; the real application-support directory; no override honored except the documented ones. |

The **reference machine** for the performance targets in
[System Requirements §6](System%20Requirements%20Document.md) is an ordinary
desktop of the class the product targets: a four-core x64 processor, 8 GB of RAM,
an SSD, and integrated graphics, running a release build over a reference library
of 20,000 cataloged files. Targets are measured there; a faster machine is not
evidence that a target is met.

---

## 7. Build & Delivery

### 7.1 Continuous integration

Every pull request runs the pipeline on both platforms. A warning fails the build
— there is no "known warnings" list, because the moment there is one, warnings
stop being read.

| Stage | Runs | Fails on |
| --- | --- | --- |
| Generate | `build_runner`, including the FFI bindings from the core's header | Generated output differing from what is committed. |
| Analyze | The analyzer with the project's rules | Any warning or error, including a layering violation. |
| Localization check | Both ARB catalogs | Any key present in one language and absent from the other. |
| Test | The unit and widget suite, with coverage | Any failing test. |
| Vendored engine | `tools/check-webview-cef-fork.sh` against the upstream `webview_cef` release, and the fork's native policy tests (`third_party/webview_cef/test/native/run.sh`) | Any file differing from upstream that `FORK.md` does not list, a patched file without its fork notice, or a failing policy test. |
| Integration test | The integration suite on a Windows runner and an Ubuntu runner. On Ubuntu, AppArmor's restriction on unprivileged user namespaces is lifted first, so the saved-page test runs the real sandboxed engine | Any failing test on either platform. |
| Build | A release build for Windows and for Linux | Either platform failing to build. |

### 7.2 Packaging

Packages are produced from the same pipeline on a tagged release — a `v<version>`
tag on the merge commit of a `release/<version>` pull request into `main` (see
[CONTRIBUTING.md](../../CONTRIBUTING.md#releasing)) — each bundling the
Alexandria core's shared library for its platform, and are published as a
GitHub Release:

| Platform | Packages |
| --- | --- |
| Windows | An MSIX package, an installer executable, and a portable `.zip`. |
| Linux | An AppImage, a `.deb`, a Flatpak, a self-extracting installer, and a portable `.tar.gz`. |

**Deferred decision — signing.** Code signing for the Windows packages requires a
certificate the project does not yet hold, and Flatpak distribution through a
public remote requires an account that does not yet exist. Both are recorded here
as deliberately deferred, to be settled before the first public release; until
then, packages are produced unsigned. The 0.x releases that carry them are
ordinary releases: the release pipeline marks only a SemVer pre-release version
(such as `1.0.0-rc.1`) as a prerelease. Neither blocks any use case.

**Checksums.** Because the packages are unsigned, an update's integrity rests on
HTTPS and a SHA-256 the release publishes next to its packages:
`alexandria-<version>-linux-SHA256SUMS`, covering every Linux package, and
`alexandria-<version>-windows-SHA256SUMS`, covering the `.exe`, `.zip` and
`.msix`. Each is `sha256sum` output, `<hex>  <file name>`, one line per file.
The application installs an update only after the download matches its line
(UC-51). A release that publishes no checksums cannot be installed by the
application, which offers its release page instead; releases up to and including
1.0.1 publish none, so the first release that does is installed by hand, once.

**The page engine's sandbox on Linux packages.** The saved-page engine (UC-25)
runs only inside Chromium's sandbox, and the application draws the page without
it, as widgets, on a machine where that sandbox cannot run (NFR-12;
`third_party/webview_cef/FORK.md`). On Linux the sandbox needs unprivileged user
namespaces, or the setuid helper `lib/chrome-sandbox` installed owned by root
with mode 4755. Ubuntu 23.10 and later — including 24.04, which the `.deb`
targets — restrict user namespaces through AppArmor by default.

The project ships an AppArmor profile rather than the setuid helper: it grants
the executable `userns` and confines nothing else, the way Ubuntu's own profile
for Chrome does, and puts no setuid-root binary on the machine. Writing it needs
root, so it is done where root is available:

- The `.deb`'s postinst writes `/etc/apparmor.d/alexandria` for
  `/opt/alexandria/alexandria` and loads it; removing or purging the package
  unloads and deletes it (`linux/packaging/deb/make_config.yaml`).
- The installer, run as root, writes `/etc/apparmor.d/alexandria-install` for the
  executable in its prefix, records it in its manifest, and `--uninstall` unloads
  and deletes it. A prefix holding a character AppArmor reads as a pattern gets
  no profile, with a warning.
- Both act only where AppArmor 4 (the release that brought the restriction) is
  installed; elsewhere there is nothing to grant.

The installer run as an ordinary user, the tarball and the AppImage cannot
write a system profile, so on a restricted Ubuntu those fall back to widgets,
and the viewer says why. The Flatpak cannot nest user namespaces at all. The
release build checks that the `.deb` and the root installer leave a profile
the parser accepts and take it away again. On Windows the engine is
not started at all until the runner is launched through CEF's sandbox
bootstrap.

### 7.3 What is not delivered

No installer, updater, or package in this project ever installs, updates, or
launches a *service*. The Alexandria core travels inside the application bundle as
a library. There is nothing to run in the background, nothing to open a port, and
nothing to uninstall separately. The update check (§5.4) is no exception: it is
the application itself running a release's own installer once, at the owner's
request, not an updater service.

---

## 8. Traceability

| Platform capability | Requirements |
| --- | --- |
| Project scaffold and target configuration | IR-01 |
| Feature-first layering and its enforcement | IR-02 |
| Alexandria core bindings and library loading | IR-03, IR-04 |
| Core initialization and startup verification | IR-05, IR-06 |
| Composition root and dependency binding | IR-07 |
| Typed failure model and its mapping | IR-08 |
| FFI memory and threading discipline | IR-09 |
| Theming and responsive breakpoints | IR-10 |
| Localization infrastructure | IR-11 |
| Local settings store | IR-12 |
| Logging | IR-13 |
| Test infrastructure | IR-14 |
| Continuous integration | IR-15 |
| Packaging for both platforms | IR-16 |
| Page engine isolation (vendored `webview_cef`, sandbox, folder confinement) | NFR-12, FR-VW-05, IR-15 |
| The update check, the pending-update record, and the release checksums | FR-UP-01 … FR-UP-15 |

These `IR-xx` requirements are the Definition of Done for the foundation issue in
the [README](../../README.md) backlog. They are not use cases and are not split
into separate issues: their whole purpose is to give the use-case issues somewhere
to land.
