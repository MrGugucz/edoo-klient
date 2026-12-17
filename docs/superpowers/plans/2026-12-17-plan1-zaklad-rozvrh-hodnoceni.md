# Edoo Klient – Plán 1: základ, rozvrh, hodnocení, build

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Flutter aplikace (Android + Windows), která se přihlásí přes Plus4U, okamžitě zobrazuje rozvrh a hodnocení s kalkulačkou průměru z cache s tichou obnovou, ostatní sekce zatím otevírá jako původní stránku v jejím motivu, a GitHub Actions z ní dělají APK a EXE.

**Architecture:** Síťová vrstva (Dio + vlastní úložiště cookies převzatých z webview) → sériová/paralelní fronta požadavků → cache JSON souborů se stale-while-revalidate → parsery HTML (balíček `html`) → Riverpod providery → obrazovky. Stavové požadavky (týden rozvrhu) jdou výhradně přes sériovou frontu.

**Tech Stack:** Flutter stable (Dart 3), flutter_riverpod, dio, html, flutter_inappwebview 6.x, flutter_secure_storage, shared_preferences, path_provider, connectivity_plus, GitHub Actions (subosito/flutter-action@v2, softprops/action-gh-release@v2).

**Spec:** `docs/superpowers/specs/2026-12-17-edookit-klient-design.md`

**Navazující plány:** Plán 2 = nativní Přehled + Schránka + psaní zpráv a vratné akce. Plán 3 = všechny ostatní sekce nativně + robustní pojistka. Tento plán dodává pojistku (původní stránka ve webview) už teď, aby aplikace byla od začátku kompletní.

## Global Constraints

- Projekt: `C:\Users\uzivatel\Documents\claude\edookit-app`, Dart balíček `edoo_klient`, zobrazovaný název „Edoo Klient“, GitHub repo `MrGugucz/edoo-klient` **veřejné**.
- Flutter: `C:\Users\uzivatel\dev\flutter\bin\flutter.bat` (v příkazech níže `$F`). Do systémové PATH nezapisovat; v každém PowerShell volání `$F="C:\Users\uzivatel\dev\flutter\bin\flutter.bat"`.
- Platformy: `android`, `windows`. Žádné iOS/macOS/web/linux složky.
- Výchozí škola: `sos-nmor.edookit.net`; adresa školy je nastavitelná.
- **Žádné kolečko načítání** při přepínání sekcí/týdnů; první spuštění bez cache = skeleton.
- Motiv: `system` (výchozí) / `light` / `dark`.
- Písmo Source Sans 3 (OFL) přibalené v `assets/fonts/`, žádné stahování za běhu.
- Logo Edookitu (sova) ani icon font `edoo-icon` **nekopírovat**; v horní liště textový název „Edoo Klient“, ikony z Material Symbols. README: „Neoficiální klient, bez vazby na Edookit s.r.o.“
- **Fixtures z živého účtu před commitem anonymizovat:** celá jména osob → smyšlená (žák „Jan Novák“, učitelé „Učitel A/B/…“), `personId`/`studentToShow` → `10000`, třída → `2.XYZ`, host `sos-nmor.edookit.net` → `skola.edookit.net`, e-maily odstranit. Zkratky učitelů (3 písmena) a známky zůstávají.
- Nevratné akce na živém účtu nikdy neprovádět (odeslat zprávu, omluvenka, zápis, souhlas, odškrtnutí úkolu).
- Šetrnost k serveru: max. 3 paralelní nestavové požadavky, stavové sériově.
- Vzorec průměru: Σ(hodnota·váha)/Σváha; `x/y` = x+0,5; nepočítají se souhrnné (oranžové `#ea8400`, `font-size:140%`), `Nehodnoceno`, `N`, položky označené `nez.`.

## Review Focus

1. **Session vyprší uprostřed přednačítání** (server vrátí přihlašovací stránku / redirect na Plus4U) → fronta se pozastaví, cache zůstane vidět, uživatel dostane **jednu** výzvu k přihlášení, ne N. Test v Task 3 + Task 4.
2. **Aplikace byla zabita uprostřed přednačítání týdnů** → filtr na serveru zůstal posunutý; po startu musí první stavová operace být reset, než se použije relativní posun. Test v Task 8.
3. **Předmět bez započitatelných známek** (jen `N`, jen souhrnná) → průměr „–“, žádné dělení nulou; přidání vlastní známky průměr hned zobrazí. Test v Task 9.
4. **Prázdný týden (prázdniny 21. 12. – 3. 1.)** → prázdná mřížka s textem „Žádné hodiny“, ne chyba parseru. Test v Task 7 (fixture `timetable_week_empty.html`).
5. **Offline při startu** → s cache: data + štítek „Offline · data z HH:MM“, bez kolečka; bez cache: skeleton + „Nelze se připojit“ + Zkusit znovu. Test v Task 4 (resource) a Task 11 (widget).

---

## Struktura souborů

```
lib/
  main.dart                         – bootstrap, ProviderScope
  app.dart                          – MaterialApp, motivy, router login/shell
  core/settings.dart                – AppSettings + SettingsStore
  core/theme.dart                   – EdooColors (light/dark), buildTheme()
  core/session/cookie_vault.dart    – šifrované uložení cookies + UA
  core/session/edoo_client.dart     – HTTP klient, detekce vypršení session
  core/session/keep_alive.dart      – periodické /oidc/extendSession
  core/sync/cache_store.dart        – JSON soubory v app support dir
  core/sync/fetch_queue.dart        – sériová + paralelní fronta s prioritou
  core/sync/cached_resource.dart    – stale-while-revalidate stream
  core/sync/preloader.dart          – pořadí přednačítání
  features/login/login_detector.dart, login_screen.dart, login_webview.dart
  features/shell/menu_parser.dart, app_shell.dart, more_screen.dart, fallback_page.dart
  features/timetable/timetable_models.dart, timetable_parser.dart, week_order.dart,
                     timetable_repository.dart, timetable_screen.dart, lesson_sheet.dart
  features/grades/grade_models.dart, grades_parser.dart, average.dart,
                  custom_grades_store.dart, grades_repository.dart,
                  grades_screen.dart, subject_card.dart, gauge.dart, add_grade_sheet.dart
  features/settings/settings_screen.dart
  ui/skeleton.dart, ui/sync_bar.dart
test/fixtures/*.html                – anonymizované vzorky
test/...                            – zrcadlí lib/
.github/workflows/ci.yml, release.yml
```

---

### Task 1: Nástroje, kostra projektu, motivy, nastavení

**Files:**
- Create: `pubspec.yaml`, `lib/main.dart`, `lib/app.dart`, `lib/core/settings.dart`, `lib/core/theme.dart`, `assets/fonts/SourceSans3-{Regular,SemiBold,Bold}.ttf`, `.github/workflows/ci.yml`, `README.md`, `.gitignore`
- Test: `test/core/settings_test.dart`

**Interfaces:**
- Produces:
  - `enum AppThemeMode { system, light, dark }`
  - `class AppSettings { AppThemeMode themeMode; String schoolHost; bool preloadOnCellular; }` (výchozí `system`, `sos-nmor.edookit.net`, `true`), `copyWith`
  - `class SettingsStore { SettingsStore(SharedPreferences); AppSettings load(); Future<void> save(AppSettings); }`
  - `final settingsProvider` (Riverpod `NotifierProvider<SettingsNotifier, AppSettings>`)
  - `class EdooColors extends ThemeExtension<EdooColors>` s poli `accent, card, cardBorder, gradeNormal, gradeSummary, gradeCustom, changed, cancelled, gaugeGood, gaugeMid, gaugeBad`; `ThemeData buildTheme(Brightness)`

- [ ] **Step 1: Nainstalovat Flutter**
  `git clone https://github.com/flutter/flutter.git -b stable C:\Users\uzivatel\dev\flutter`, pak `& $F --version` a `& $F config --no-analytics`. Expected: vypíše verzi stable.
- [ ] **Step 2: Vytvořit projekt** v existující složce: `& $F create --org cz.edooklient --project-name edoo_klient --platforms android,windows .` a `git init`. Přidat závislosti z Tech Stack (`& $F pub add …`), `mocktail` a `http_mock_adapter` jako dev. Stáhnout Source Sans 3 TTF z `github.com/adobe-fonts/source-sans` (release), zaregistrovat v pubspec jako rodinu `SourceSans3`.
- [ ] **Step 3: Napsat failing test** `settings_test.dart`:
  - `load()` na prázdných prefs → `themeMode == AppThemeMode.system`, `schoolHost == 'sos-nmor.edookit.net'`, `preloadOnCellular == true`
  - `save(dark, 'x.edookit.net', false)` a nový `SettingsStore(...).load()` vrátí totéž
- [ ] **Step 4:** `& $F test test/core/settings_test.dart` → FAIL (neexistuje).
- [ ] **Step 5: Implementovat** `settings.dart` a `theme.dart`. Barvy světlého motivu odvodit z `https://sos-nmor.edookit.net/css/styles.css` (akcent, karty, hnědá známek `#572c18`, oranžová souhrnných `#ea8400`). Tmavý motiv (moje volba): pozadí `#121417`, karta `#1C1F24`, okraj `#2A2F36`, text `#E6E8EB`, známka `#D9A27E`, souhrnná `#FF9F2E`, vlastní známka `#7C9CFF`. `app.dart`: `MaterialApp` s `themeMode` z nastavení, prozatím prázdná domovská stránka.
- [ ] **Step 6:** test → PASS; `& $F analyze` → No issues.
- [ ] **Step 7: CI** `ci.yml`: na push/PR, ubuntu, `subosito/flutter-action@v2` (channel stable, cache true), `flutter analyze` + `flutter test`. README s upozorněním o neoficiálnosti.
- [ ] **Step 8: Commit** `chore: kostra projektu, motivy, nastavení`.

### Task 2: Zachycení a anonymizace fixtures

**Files:**
- Create: `test/fixtures/{dashboard,timetable_week,timetable_week_empty,evaluation_subjects,evaluation_listing,login_page}.html`
- Create (mimo repo): `C:\Users\uzivatel\AppData\Local\Temp\claude\s\973308580505\scratchpad\anonymize.ps1`

- [ ] **Step 1:** V built-in prohlížeči (přihlášená session) stáhnout přes `fetch` a uložit: `/` → dashboard, `/timetable/?do=familyTimetable-resetFilter` pak `/timetable/` (týden 14.–20. 12. 2026) → timetable_week, `/timetable/?familyTimetable-value=7&do=familyTimetable-changeFilter` (21.–27. 12.) → timetable_week_empty **a hned reset**, `/evaluation/` → evaluation_subjects, `/evaluation/listing` → evaluation_listing. `login_page`: `Invoke-WebRequest https://sos-nmor.edookit.net/ -MaximumRedirection 5` bez cookies, uložit HTML a do komentáře na první řádek finální URL.
- [ ] **Step 2:** Anonymizovat skriptem podle Global Constraints (seznam reálných jmen sestavit z fixtures – drží se jen ve scratchpadu, necommitovat).
- [ ] **Step 3: Ověřit:** `Select-String -Path test/fixtures/*.html -Pattern 'sos-nmor|10469|2\.DOS|@'` → žádný výsledek; ručně projít, že v `evaluation_subjects` je ČJL průměr `1,57` a známka `2/3` s `Váha: 0.4`. Pokud týden 21.–27. 12. není prázdný, zvolit jiný prázdný týden a zapsat do commit zprávy který.
- [ ] **Step 4: Commit** `test: anonymizované HTML vzorky`.

### Task 3: Session – cookies a HTTP klient

**Files:**
- Create: `lib/core/session/cookie_vault.dart`, `lib/core/session/edoo_client.dart`, `lib/features/login/login_detector.dart`
- Test: `test/core/session/edoo_client_test.dart`, `test/features/login/login_detector_test.dart`

**Interfaces:**
- Consumes: `AppSettings.schoolHost`
- Produces:
  - `class StoredCookie { String name, value, domain, path; DateTime? expires; bool httpOnly, secure; }` + JSON
  - `class CookieVault { Future<List<StoredCookie>> load(); Future<void> save(List<StoredCookie>); Future<void> clear(); Future<String?> userAgent(); Future<void> setUserAgent(String); }` (flutter_secure_storage)
  - `bool isLoggedInPage(String html)` – obsahuje odkaz `/user/logout`
  - `bool isLoginRedirect(Uri finalUrl, String schoolHost, String html)` – host ≠ schoolHost, nebo cesta začíná `/user/login`, nebo `!isLoggedInPage(html)` u HTML stránky
  - `class SessionExpiredException implements Exception`
  - `class EdooClient { EdooClient({required String host, required CookieVault vault, Dio? dio}); Future<String> getHtml(String pathAndQuery); Future<String> postForm(String path, Map<String, String> fields); Future<void> extendSession(); }` – posílá `Cookie` z vaultu, UA z vaultu, slučuje `Set-Cookie` zpět do vaultu, následuje redirecty, při `isLoginRedirect` hází `SessionExpiredException`
  - `final edooClientProvider`

- [ ] **Step 1: Failing testy** `login_detector_test`: `isLoggedInPage(dashboard) == true`, `isLoggedInPage(login_page) == false`, `isLoginRedirect(Uri.parse('https://uuidentity.plus4u.net/...'), 'skola.edookit.net', '') == true`.
- [ ] **Step 2: Failing testy** `edoo_client_test` (Dio + `http_mock_adapter`):
  - `getHtml('/timetable/')` pošle hlavičku `Cookie: a=1; b=2` z vaultu a vrátí tělo
  - odpověď se `Set-Cookie: b=3` → vault obsahuje `b=3`
  - odpověď s tělem `login_page` → `throwsA(isA<SessionExpiredException>())`
  - `extendSession()` pošle `POST /oidc/extendSession`
- [ ] **Step 3:** `& $F test test/core/session test/features/login` → FAIL.
- [ ] **Step 4: Implementovat** podle Interfaces. Doménu cookies filtrovat na `schoolHost` (a nadřazenou doménu, pokud cookie má `.edookit.net`).
- [ ] **Step 5:** testy → PASS.
- [ ] **Step 6: Commit** `feat: session, cookies a HTTP klient`.

### Task 4: Cache, fronta a stale-while-revalidate

**Files:**
- Create: `lib/core/sync/cache_store.dart`, `lib/core/sync/fetch_queue.dart`, `lib/core/sync/cached_resource.dart`
- Test: `test/core/sync/{cache_store,fetch_queue,cached_resource}_test.dart`

**Interfaces:**
- Produces:
  - `class CacheEntry { Object? json; DateTime fetchedAt; }`
  - `class CacheStore { CacheStore(Directory dir); Future<CacheEntry?> read(String key); Future<void> write(String key, Object? json); Future<void> clear(); }` – jeden soubor na klíč (`key` → bezpečný název souboru), zápis přes dočasný soubor + rename
  - `enum Priority { user, background }`
  - `class FetchQueue { FetchQueue({int poolSize = 3}); Future<T> run<T>(Future<T> Function() job, {bool stateful = false, Priority priority = Priority.background}); void pause(); void resume(); bool get paused; }` – stateful úlohy nikdy souběžně; `user` předbíhá čekající `background`; při `SessionExpiredException` z úlohy se fronta sama `pause()` a výjimku propaguje; úlohy čekající v pauze doběhnou po `resume()`
  - `class ResourceState<T> { T? data; DateTime? fetchedAt; bool refreshing; bool offline; Object? error; }`
  - `class CachedResource<T> { CachedResource({required String key, required CacheStore cache, required FetchQueue queue, required Future<T> Function() fetch, required Object? Function(T) toJson, required T Function(Object?) fromJson, Duration maxAge = const Duration(minutes: 5), bool stateful = false}); Stream<ResourceState<T>> watch(); Future<void> refresh({bool force = false, Priority priority = Priority.user}); }`
  - `final sessionExpiredProvider` (StateProvider<bool>) – nastaví se jednou při první `SessionExpiredException`

- [ ] **Step 1: Failing testy:**
  - cache_store: write/read round-trip; `read` neexistujícího klíče → null
  - fetch_queue: 5 stateful úloh s `Future.delayed` → max souběžnost 1; 10 nestavových → max souběžnost 3; ve frontě 3× background + pak 1× user → user doběhne jako druhá (po právě běžící); úloha hodí `SessionExpiredException` → `paused == true`, další úloha neběží, po `resume()` doběhne
  - cached_resource: s cache „A“ a fetch vracejícím „B“ → stream emituje `data A refreshing true`, pak `data B refreshing false`; fetch hází `SocketException` → poslední stav `data A, offline true`, žádná výjimka ven; bez cache + offline → `data null, offline true`; cache mladší než `maxAge` a `force=false` → fetch se nezavolá
- [ ] **Step 2:** testy → FAIL.
- [ ] **Step 3: Implementovat.** Fronta: dvě FIFO fronty podle priority, semafor pro pool, mutex pro stateful.
- [ ] **Step 4:** testy → PASS.
- [ ] **Step 5: Commit** `feat: cache, fronta a stale-while-revalidate`.

### Task 5: Přihlášení přes Plus4U a udržování session

**Files:**
- Create: `lib/features/login/login_screen.dart`, `lib/features/login/login_webview.dart`, `lib/core/session/keep_alive.dart`
- Modify: `lib/app.dart` (router: bez cookies → LoginScreen, jinak shell; `sessionExpiredProvider == true` → modální přihlášení přes shell, data zůstávají)
- Test: `test/core/session/keep_alive_test.dart`

**Interfaces:**
- Consumes: `CookieVault`, `isLoggedInPage`, `EdooClient.extendSession`, `FetchQueue.resume`, `sessionExpiredProvider`
- Produces:
  - `Future<bool> showLoginWebView(BuildContext, {required String host, bool silent = false})` – otevře `InAppWebView` na `https://<host>/`; po každém `onLoadStop` na hostu školy načte HTML (`evaluateJavascript('document.documentElement.outerHTML')`), při `isLoggedInPage` převezme `CookieManager.instance().getCookies(url: WebUri('https://<host>/'))` (včetně httpOnly) + `getDefaultUserAgent()` do vaultu a zavře se s `true`. `silent: true` = neviditelný (Offstage) pokus s timeoutem 10 s.
  - `Future<void> pushVaultToWebView(String host, CookieVault)` – před otevřením jakéhokoli webview nastaví cookies z vaultu do CookieManageru
  - `class KeepAlive { KeepAlive(EdooClient, {Duration interval = const Duration(minutes: 5)}); void start(); void stop(); }` – v Step 3 ověřit interval v `js/External/Edoo.js` (hledat `extendSession`) a převzít ho
- [ ] **Step 1: Failing test** keep_alive s `fakeAsync`: po `start()` a posunu 11 min → `extendSession` voláno 2×; po `stop()` už ne.
- [ ] **Step 2:** FAIL → **Step 3:** implementovat KeepAlive (start při `AppLifecycleState.resumed`, stop při `paused`) → **Step 4:** PASS.
- [ ] **Step 5: Implementovat** LoginScreen (logo-text, pole adresy školy předvyplněné z nastavení, tlačítko „Přihlásit přes Plus4U“) a login_webview. Při `sessionExpiredProvider`: nejdřív `silent`, pak viditelný; po úspěchu `queue.resume()` a reset providera.
- [ ] **Step 6: Ruční ověření** `& $F run -d windows`: uživatel se přihlásí (Claude heslo nezadává); po zavření webview log ukáže počet převzatých cookies > 0 a `getHtml('/')` vrátí stránku s `/user/logout`.
- [ ] **Step 7: Commit** `feat: přihlášení přes Plus4U, keep-alive`.

### Task 6: Shell, menu „Více“ a pojistka (původní stránka)

**Files:**
- Create: `lib/features/shell/menu_parser.dart`, `app_shell.dart`, `more_screen.dart`, `fallback_page.dart`, `lib/features/settings/settings_screen.dart`
- Test: `test/features/shell/menu_parser_test.dart`

**Interfaces:**
- Consumes: `EdooClient`, `CachedResource`, `pushVaultToWebView`, `settingsProvider`
- Produces:
  - `class MenuItem { String title; String href; List<MenuItem> children; }`
  - `List<MenuItem> parseMainMenu(String html)` – z `li` s `a.desktop` + `ul.submenu`; vynechá přepínač roků (`termSelector`), Odhlásit a externí odkazy
  - `final nativeRoutes = <String, WidgetBuilder>{ '/timetable/': …, '/evaluation/': … }` – rozšiřují další tasky/plány
  - `class FallbackPage extends StatelessWidget { FallbackPage({required String path, required String title}); }` – InAppWebView na `https://<host><path>`; po `onLoadStop` vloží CSS skrývající levé menu a horní lištu webu (selektory zjistit z dashboard fixture) a v tmavém motivu `html{filter:invert(1) hue-rotate(180deg);background:#fff} img,video,svg,.eval_arc{filter:invert(1) hue-rotate(180deg)}`. Odkazy na stejný host zůstávají uvnitř; pokud cesta má nativní obrazovku, otevře ji místo webu.
- [ ] **Step 1: Failing test** `parseMainMenu(dashboard)`: obsahuje položku „Hodnocení“ s dítětem `('Výpis hodnocení', '/evaluation/listing')`; „Docházka“ má 4 děti; žádná položka nemá href obsahující `termSelector`; první položka je „Hlavní panel“.
- [ ] **Step 2:** FAIL → **Step 3:** implementovat (`href` ořezat o whitespace) → **Step 4:** PASS.
- [ ] **Step 5: Implementovat shell:** `NavigationBar` se 5 záložkami Přehled (`/` → zatím FallbackPage), Rozvrh, Hodnocení, Schránka (`/overview/updates` → FallbackPage), Více. Přepínání záložek `IndexedStack` (zachovává stav, okamžité) + jemný fade/slide 200 ms. MoreScreen: menu z cache dashboardu (`CachedResource` klíč `menu`), sekce s rozbalitelnými dětmi, na konci „Nastavení aplikace“ a „Odhlásit“. SettingsScreen: motiv (3 volby), adresa školy, přednačítání na mobilních datech, Smazat cache. Odhlásit: best-effort `GET /user/logout`, `vault.clear()`, `CookieManager.deleteAllCookies()`, `cache.clear()`, na LoginScreen.
- [ ] **Step 6: Ruční ověření** na Windows: Více ukazuje sekce jako web; „Výukové materiály“ otevře stránku bez levého menu, v tmavém motivu tmavou; přepnutí motivu v nastavení změní aplikaci hned.
- [ ] **Step 7: Commit** `feat: shell, menu Více, pojistka webview, nastavení`.

### Task 7: Parser rozvrhu a pořadí týdnů

**Files:**
- Create: `lib/features/timetable/timetable_models.dart`, `timetable_parser.dart`, `week_order.dart`
- Test: `test/features/timetable/timetable_parser_test.dart`, `week_order_test.dart`

**Interfaces:**
- Produces:
  - `class Period { int number; String start; String end; }`
  - `class Lesson { String id; DateTime day; int period; int span; String subject; String? teacher; String? room; String? group; bool changed; bool cancelled; List<String> detailLines; }` (`span` = počet hodin podle `data-size`; `detailLines` = řádky okna „Informace o hodině“)
  - `class TimetableWeek { DateTime monday; List<Period> periods; List<DateTime> days; List<Lesson> lessons; }` + `toJson/fromJson`
  - `TimetableWeek parseTimetableWeek(String html, {required DateTime expectedMonday})` – rok doplní z `expectedMonday` (přechod prosinec/leden); `monday` vezme z „Týden od D. M. do …“; hází `FormatException`, pokud nadpis chybí
  - `List<int> weekPreloadOrder({int ahead = 8, int back = 4})` – vzor „dva dopředu, jeden zpět“
  - `List<int> extendToSchoolYearEnd(DateTime currentMonday, int lastOffset)` – další týdny dopředu do 30. 6. školního roku
- [ ] **Step 1: Failing testy** (`expectedMonday = DateTime(2026,12,14)`):
  - `monday == DateTime(2026,12,14)`, `days.length == 5`, `periods.first` = `(1,'07:30','08:15')`, `periods.length == 7`
  - lekce 14. 12., hodina 1: `subject 'PRX'`, `teacher 'Bar'`
  - lekce 16. 12., hodina 5: `subject 'EKO'`, `changed == true`
  - 17. 12. existuje lekce s `cancelled == true`
  - lekce s `room == '170'` existuje; každá lekce má neprázdné `detailLines`
  - prázdný týden (`timetable_week_empty`, expectedMonday 21. 12.) → `lessons.isEmpty`, `monday == DateTime(2026,12,21)`
  - JSON round-trip zachová počet lekcí
  - `weekPreloadOrder() == [0,1,-1,2,3,-2,4,5,-3,6,7,-4,8]`
  - `extendToSchoolYearEnd(DateTime(2026,12,14), 8)` začíná `9` a končí offsetem týdne obsahujícího 28. 6. 2027
- [ ] **Step 2:** FAIL → **Step 3: Implementovat.** Lekce = `a.lesson`; den z `span[data-day]` (`yyyy_MM_dd`); hodina z `data-posleft` ÷ `data-size` + 1; `changed` = inline styl obsahuje `#ea8400`; `cancelled` = text „Zrušeno“; detail z předrenderovaného okna – vazbu lekce→okno najít ve fixture (id/hash) a popsat v komentáři parseru.
- [ ] **Step 4:** PASS → **Step 5: Commit** `feat: parser rozvrhu a pořadí přednačítání`.

### Task 8: Repozitář rozvrhu a obrazovka

**Files:**
- Create: `lib/features/timetable/timetable_repository.dart`, `timetable_screen.dart`, `lesson_sheet.dart`, `lib/ui/skeleton.dart`, `lib/ui/sync_bar.dart`
- Modify: `lib/features/shell/app_shell.dart` (záložka Rozvrh), `nativeRoutes`
- Test: `test/features/timetable/timetable_repository_test.dart`

**Interfaces:**
- Consumes: `EdooClient.getHtml`, `FetchQueue.run(stateful: true)`, `CacheStore`, `parseTimetableWeek`, `weekPreloadOrder`
- Produces:
  - `class TimetableRepository { TimetableRepository(EdooClient, FetchQueue, CacheStore, {DateTime Function() now}); DateTime get currentMonday; Stream<ResourceState<TimetableWeek>> watchWeek(int offset); Future<void> fetchWeek(int offset, {Priority priority}); Future<void> preloadWeeks(List<int> offsets); }`
  - klíč cache `timetable:<yyyy-MM-dd>` pondělí týdne
- Pravidla (v jedné stateful úloze na týden):
  - interní `int? _serverOffsetDays` – `null` = neznámý stav serveru (start aplikace)
  - když `null`: `GET /timetable/?do=familyTimetable-resetFilter`, pak `_serverOffsetDays = 0`
  - delta = `offset*7 - _serverOffsetDays`; delta 0 → `GET /timetable/`, jinak `GET /timetable/?familyTimetable-value=<delta>&do=familyTimetable-changeFilter`; po úspěchu `_serverOffsetDays = offset*7`
  - ověření: `parsed.monday == currentMonday + offset*7`, jinak `_serverOffsetDays = null` a jeden opakovaný pokus; druhé selhání = chyba resource
  - `preloadWeeks` po posledním týdnu vždy reset (`_serverOffsetDays = 0`), i při chybě (`finally`)
- [ ] **Step 1: Failing testy** (fake `EdooClient` vracející fixture podle URL a logující volání):
  - první `fetchWeek(0)` → volání `[reset, /timetable/]`
  - `fetchWeek(0)` pak `fetchWeek(2)` → druhé volání `value=14`; pak `fetchWeek(-1)` → `value=-21`
  - `preloadWeeks([1,-1])` → poslední volání je reset
  - server vrátí jiný týden, než se čekalo → reset + opakování; výsledek uložen pod správným klíčem
  - nový repozitář (simulace restartu) → první volání je reset (Review Focus 2)
- [ ] **Step 2:** FAIL → **Step 3:** implementovat → **Step 4:** PASS.
- [ ] **Step 5: Obrazovka.** `PageView` přes týdny (index 1000 = offset 0), každá stránka `watchWeek(offset)`; při změně stránky `fetchWeek(offset, priority: user)`. Mřížka věrná Edookitu (dny × hodiny, dlaždice se zkratkou předmětu velkým písmem, učitel vlevo dole, učebna vpravo dole, oranžový okraj = změna, „Zrušeno“ = přeškrtnutá/oranžová dlaždice). Pod šířkou 600 px přepínač Týden/Den (Den = svislý seznam dne, výchozí dnešní). Hlavička „Týden od … do …“ + „Aktuální týden“. Klepnutí na lekci → `lesson_sheet` (spodní panel s `detailLines`). Bez dat → `Skeleton` mřížky; prázdný týden → „Žádné hodiny“. `SyncBar` = 2px indeterminate linka nahoře jen při `refreshing`, štítek „Offline · data z HH:MM“ při `offline`. Pull-to-refresh.
- [ ] **Step 6: Ruční ověření** na Windows: listování týdny je okamžité po přednačtení; v prohlížeči po skončení `/timetable/` ukazuje aktuální týden.
- [ ] **Step 7: Commit** `feat: rozvrh s přednačítáním týdnů`.

### Task 9: Parser hodnocení a výpočet průměru

**Files:**
- Create: `lib/features/grades/grade_models.dart`, `grades_parser.dart`, `average.dart`
- Test: `test/features/grades/{grades_parser,average}_test.dart`

**Interfaces:**
- Produces:
  - `class Grade { String id; String raw; double? value; double? weight; String? topic; DateTime? date; bool summary; bool excluded; String? teacher; }` (`id` = `evaluationId` když je k dispozici, jinak `subjectCode|index`)
  - `class CustomGrade { String id; String courseId; String periodLabel; double value; double weight; }` + JSON (používá Task 10)
  - `class GradeScale { List<({int mark, double below})> steps; int markFor(double avg); }` z title „5: Hůře než 4.5, 4: Lépe než 4.5, …“; výchozí 1,5/2,5/3,5/4,5
  - `class SubjectGrades { String courseId; String code; String name; String? teacher; String periodLabel; double? shownAverage; GradeScale scale; List<String> attendance; List<Grade> grades; }`
  - `double? parseGradeValue(String raw)` – `'1'`→1, `'2/3'`→2.5, `'1/2'`→1.5, `'Nehodnoceno'`/`'N'`/`''`→null
  - `List<SubjectGrades> parseSubjects(String html)` – z `/evaluation/` (`.cssHack-box ul.table_row`, období z `th`, průměr z `.arc`, známky ze `span[title*="Váha"]`, souhrnné podle stylu, `nez.` → `excluded`)
  - `List<Grade> parseListing(String html)` + `String courseIdOf(Grade)` – z `/evaluation/listing` (`ul.table_row`, datum z `span[title]` v `.c3`)
  - `List<SubjectGrades> mergeListing(List<SubjectGrades>, List<Grade> listing)` – doplní `date`, `teacher`, `id` podle courseId + téma + hodnota + váha (v pořadí)
  - `double? weightedAverage(Iterable<({double value, double weight})>)` – null při Σváha = 0
  - `double? subjectAverage(SubjectGrades, {Set<String> excludedIds = const {}, List<CustomGrade> custom = const []})`
- [ ] **Step 1: Failing testy:**
  - `parseGradeValue` pro všech 6 vstupů výše
  - ČJL z fixture: `shownAverage == 1.57`, `periodLabel == '1. pololetí 26/27'`, obsahuje `Grade(raw '2/3', weight 0.4)`
  - **akceptační:** pro každý předmět z fixture s `shownAverage != null`: `(subjectAverage(s)! - s.shownAverage!).abs() < 0.006`
  - předmět s jen `N` / jen souhrnnou známkou → `subjectAverage == null` (Review Focus 3); s přidanou vlastní 2 (váha 1) → `2.0`
  - `excludedIds` s jedinou jedničkou ČJL → průměr se změní a ≠ 1.57
  - `GradeScale.markFor(1.57) == 2`, `markFor(1.49) == 1`
  - `parseListing`: první položka `raw '2'`, `weight 0.6`, `date 2026-12-17`, `id '909260'`; souhrnné položky mají `summary == true` a `weight == null`
- [ ] **Step 2:** FAIL → **Step 3:** implementovat → **Step 4:** PASS (pokud akceptační test pro některý předmět selže, nejdřív zjistit pravidlo z dat, upravit vzorec a zapsat zjištění do spec).
- [ ] **Step 5: Commit** `feat: parser hodnocení a vážený průměr`.

### Task 10: Hodnocení po předmětech + kalkulačka

**Files:**
- Create: `lib/features/grades/custom_grades_store.dart`, `grades_repository.dart`, `grades_screen.dart`, `subject_card.dart`, `gauge.dart`, `add_grade_sheet.dart`
- Modify: `app_shell.dart` (záložka Hodnocení), `nativeRoutes` (`/evaluation/`, `/evaluation/listing` → stejná obrazovka)
- Test: `test/features/grades/custom_grades_store_test.dart`, `test/features/grades/subject_card_test.dart`

**Interfaces:**
- Consumes: `parseSubjects`, `parseListing`, `mergeListing`, `subjectAverage`, `CachedResource`
- Produces:
  - `CustomGrade` z `grade_models.dart` (Task 9)
  - `class CustomGradesStore { Future<List<CustomGrade>> forSubject(String courseId, String periodLabel); Future<void> add(CustomGrade); Future<void> remove(String id); }` (shared_preferences JSON)
  - `GradesRepository.watch()` → `Stream<ResourceState<List<SubjectGrades>>>` (dva nestavové požadavky paralelně, výsledek sloučen, klíč cache `grades`)
- [ ] **Step 1: Failing testy:** store add/remove/forSubject filtruje podle předmětu i období; widget test `SubjectCard` (ČJL z fixture) po přidání vlastní 4 s váhou 0.6 zobrazí text `1,57 → ` a nový průměr se dvěma desetinnými místy s čárkou; klepnutí na skutečnou známku ji přeškrtne a průměr se přepočítá.
- [ ] **Step 2:** FAIL → **Step 3:** implementovat.
  - Karta věrná Edookitu: název předmětu (modrý), učitel, docházka %, řádek známek (souhrnné oranžově a větší), vpravo `Gauge` (CustomPainter: půlkruh 5→1, zelená u 1, oranžová uprostřed, červená u 5, ručička, průměr pod ní „1,57“).
  - Klepnutí rozbalí kartu (`AnimatedSize` 250 ms): seznam známek (hodnota · téma · váha · datum), vlastní známky barvou `gradeCustom` s ✕; tlačítko „+ Přidat známku“ → `add_grade_sheet`: známky 1, 1-2, 2, … 5 jako chips, váha jako chips z vah použitých v předmětu + „Vlastní“ (číselné pole); „Přidat“.
  - Budík ukazuje skutečný průměr; při úpravách text „skutečný → upravený“ a ručička animuje na upravený. Vyřazení skutečné známky platí jen do zavření obrazovky.
  - Nahoře přepínač „Po předmětech / Výpis“ (výpis = chronologický seznam z listingu s váhami viditelnými rovnou).
- [ ] **Step 4:** PASS → **Step 5: Ruční ověření** na Windows: průměry na kartách sedí s webem; vlastní známka přežije restart aplikace.
- [ ] **Step 6: Commit** `feat: hodnocení po předmětech s kalkulačkou`.

### Task 11: Přednačítání po startu a stavy offline

**Files:**
- Create: `lib/core/sync/preloader.dart`
- Modify: `lib/app.dart` (spuštění po přihlášení a při `resumed`)
- Test: `test/core/sync/preloader_test.dart`, `test/ui/sync_bar_test.dart`

**Interfaces:**
- Consumes: `CachedResource.refresh`, `TimetableRepository.preloadWeeks`, `weekPreloadOrder`, `extendToSchoolYearEnd`, `settingsProvider`, `connectivity_plus`
- Produces: `class Preloader { Preloader({required List<Future<void> Function()> steps, required Future<bool> Function() allowed}); Future<void> run(); void cancel(); }` + `buildPreloadSteps(ref)` v pořadí: menu/dashboard → rozvrh offset 0 → hodnocení → schránka (`/overview/updates` jen do cache HTML pro plán 2) → `preloadWeeks(weekPreloadOrder())` → `preloadWeeks(extendToSchoolYearEnd(...))` s pauzou 2 s mezi týdny
- [ ] **Step 1: Failing testy:** kroky běží v daném pořadí; `allowed()` false (mobilní data + `preloadOnCellular == false`) → žádný krok neběží; `cancel()` uprostřed → další kroky neběží; `SyncBar` s `offline: true, fetchedAt 14:05` zobrazí „Offline · data z 14:05“, s `data == null && offline` zobrazí „Nelze se připojit“ a tlačítko „Zkusit znovu“.
- [ ] **Step 2:** FAIL → **Step 3:** implementovat → **Step 4:** PASS.
- [ ] **Step 5: Commit** `feat: přednačítání po startu`.

### Task 12: Repozitář na GitHubu a release pipeline

**Files:**
- Create: `.github/workflows/release.yml`, `android/key.properties` (jen lokálně, v `.gitignore`)
- Modify: `android/app/build.gradle(.kts)` (release signing z `key.properties` nebo env, fallback debug), `README.md` (stažení, první přihlášení)

- [ ] **Step 1:** `release.yml`: trigger `push: tags: ['v*']` + `workflow_dispatch`. Job `android` (ubuntu, Java 17 temurin, flutter stable): pokud secret `ANDROID_KEYSTORE_BASE64` existuje, dekódovat do `android/app/release.jks` a zapsat `key.properties` z `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`, `ANDROID_STORE_PASSWORD`; `flutter build apk --release`; artefakt `edoo-klient-<tag>.apk`. Job `windows` (windows-latest): `flutter build windows --release`, zip `build/windows/x64/runner/Release` → `edoo-klient-<tag>-windows.zip`. Job `release` (needs obě): `softprops/action-gh-release@v2` s oběma soubory.
- [ ] **Step 2: Lokální ověření Windows buildu:** `& $F build windows --release` → `Built build\windows\x64\runner\Release\edoo_klient.exe`.
- [ ] **Step 3: Repozitář:** `gh repo create MrGugucz/edoo-klient --public --source . --push`. Pak `gh workflow run ci.yml` není potřeba – CI běží na push; ověřit `gh run list --limit 1` → `completed success`.
- [ ] **Step 4: Podpisový klíč (zeptat se uživatele, než se vytvoří):** `keytool -genkeypair -v -keystore <scratchpad>\release.jks -alias edoo -keyalg RSA -keysize 2048 -validity 10000`, nahrát přes `gh secret set ANDROID_KEYSTORE_BASE64` atd.; zálohu `.jks` a hesel předat uživateli k uschování (bez něj nelze vydávat aktualizace APK). Bez souhlasu se release podepíše debug klíčem.
- [ ] **Step 5: První release:** `git tag v0.1.0; git push origin v0.1.0`; `gh run watch` → success; `gh release view v0.1.0` obsahuje `.apk` i `-windows.zip`.
- [ ] **Step 6: Commit** `ci: release APK a EXE`.

### Task 13: Podepisování a automatické aktualizace (požadavek uživatele 2026-12-17)

**Files:**
- Create: `lib/features/update/update_checker.dart`, `update_installer.dart`, `update_banner.dart`, `windows/installer.iss`
- Modify: `android/app/src/main/AndroidManifest.xml` (`REQUEST_INSTALL_PACKAGES`, FileProvider), `.github/workflows/release.yml` (podpis, instalátor, `latest.json`)
- Test: `test/features/update/update_checker_test.dart`

**Interfaces:**
- Produces: `class UpdateInfo { String version; Uri apkUrl; Uri windowsUrl; String notes; }`; `Future<UpdateInfo?> checkForUpdate({required String currentVersion, required Dio dio})` (GitHub Releases API `repos/MrGugucz/edoo-klient/releases/latest`, porovnání semver; `null` = aktuální nebo chyba sítě); `bool isNewer(String remote, String current)`

- [ ] **Step 1: Failing testy** `isNewer('0.2.0','0.1.9')`, `isNewer('0.1.0','0.1.0') == false`, `isNewer('v0.10.0','0.9.1')`; `checkForUpdate` s FakeAdapter: release s assety `*.apk` a `*-setup.exe` → UpdateInfo; 404/síť → null.
- [ ] **Step 2:** implementace. Kontrola při startu a jednou denně, jen v release buildu; banner „Je dostupná verze X – Aktualizovat“ (žádný modální dialog).
- [ ] **Step 3: Android:** stáhnout APK do cache, spustit instalátor (FileProvider + `REQUEST_INSTALL_PACKAGES`); aktualizace projde jen se stejným podpisovým klíčem → release vždy podepsaný klíčem z Task 12/Step 4.
- [ ] **Step 4: Windows:** release vytváří per-user instalátor (Inno Setup, bez admin práv, `{localappdata}\Programs\Edoo Klient`); aplikace stáhne `-setup.exe`, spustí `/VERYSILENT /SUPPRESSMSGBOXES /NORESTART` a ukončí se; instalátor ji po dokončení znovu spustí. Podpis EXE/instalátoru podle volby uživatele (bez certifikátu = varování SmartScreen).
- [ ] **Step 5:** ověřit ručně: lokálně nainstalovaná 0.1.0 najde release 0.1.1 a aktualizuje se (Windows); APK až na telefonu uživatele.
- [ ] **Step 6: Commit** `feat: automatické aktualizace a podepsané buildy`.
