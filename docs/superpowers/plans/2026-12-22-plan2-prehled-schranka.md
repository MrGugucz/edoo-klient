# Edoo Klient – Plán 2: nativní Přehled, Schránka a psaní zpráv

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Záložky Přehled a Schránka jsou nativní, okamžité z cache, a zprávy jdou číst, archivovat, připnout, napsat i zodpovědět přímo v aplikaci.

**Architecture:** Stejná jako v plánu 1: `EdooClient` → `FetchQueue` → `CachedResource` → parsery HTML → Riverpod → obrazovky. Nově zápisové akce: jdou mimo automatické opakování, v UI se projeví hned a při chybě se vrátí. Všechny detaily (zpráva, akce, písemka, úkol, známka) mají na webu stejnou stavbu, proto je kreslí jedna obrazovka.

**Tech Stack:** jako plán 1 + `file_picker` (výběr příloh).

**Spec:** `docs/superpowers/specs/2026-12-17-edookit-klient-design.md` (tabulka „Další sekce a zápisové akce“, „Zápisové akce“, „Rozhodnutí po kontrole“)

## Global Constraints

- Platí Global Constraints plánu 1 (cesty, Flutter, motivy, písmo, max. 3 paralelní požadavky, žádné kolečko při přepínání).
- **Vzorky HTML jsou vymyšlené**, napsané ručně podle skutečné struktury. Do veřejného repozitáře nepatří žádný obsah z živého účtu: jména, zkratky učitelů, třída, známky, docházka, texty zpráv, ID osob ani souborů.
- **Akce se nikdy samy neopakují.** Odkaz s `do=` a každý POST se odešle právě jednou; při chybě spojení rozhoduje uživatel.
- Nevratné akce (odeslání zprávy a odpovědi) naostro zkouší jen uživatel. Vratné (archivovat/vrátit, připnout/odepnout, vše přečtené/vrátit) smí stavitel ověřit na živém účtu a hned vrátit.
- Obrázky odznaků ani ikony Edookitu nekopírovat; použít Material Symbols v podobných barvách.
- Sekce, které parser nepozná, otevře dosavadní `FallbackPage`.

## Review Focus

1. **Spojení spadne během odesílání zprávy** → aplikace neví, jestli odešla: nic neopakuje, rozepsaný text zůstane, nabídne „Zkontrolovat odeslané“. Test v Task 7.
2. **Přihlášení vyprší při psaní** → text a přílohy zůstanou, po obnovení se vezme nový formulářový token a uživatel odešle znovu sám. Test v Task 7.
3. **Archivace offline nebo s chybou** → položka se vrátí na místo a ukáže se hláška. Test v Task 4.
4. **Zpráva s cizím HTML** (tabulky, vložené styly, `javascript:` odkaz, obří obrázek) → čitelný text bez pádu, nebezpečný odkaz se neotevře. Test v Task 3.
5. **Prázdný Přehled** (žádné známky, odznaky, docházka; škola některý box nemá) → box se vynechá, ostatní zůstanou. Test v Task 5.

---

## Zjištění z průzkumu (2026-12-22)

- `/overview/updates` obsahuje celou schránku najednou (~600 KB, stovky položek). Položka = `#inbox-grid > .item` bez tříd `archive-notification` a `inbox-help`; druh je třída `inboxMessage | assignment | exam | evaluation | event`, nepřečtená má `unread`. Uvnitř: `.object-name a` (název + odkaz na detail), `.object-type`, `.duedate`, `.description` (začátek textu), `.creator`, `.time` („23. 11. 2026, 10:17“), odkaz `a.reply`.
- Každá položka má `objectId` + `objectTable` a akce `updates-archive`, `updates-unarchive`, `updates-star`, `updates-unstar`: `/overview/updates?updates-objectId=<id>&updates-objectTable=<tabulka>&do=<akce>`. Písemky i úkoly mají `objectTable=datatemplate.assignment`.
- Stažení seznamu položky neoznačuje jako přečtené; jestli to dělá otevření detailu, ověří Task 4.
- Detaily: řádky `.ft_row` = `.ft_c1` (popisek) + `.ft_c2` (hodnota; formátovaný text v `.rich_content`). Prázdná hodnota je „—“. Přílohy: `.files_table ul.table_row` s `a.more` (název) a `a.downloadLink` (`/handler/download/file…`).
- Přehled: `#whats-new-container` (nepřečtené; přečtení `do=dashboard-whatsNew-markAsRead` s `postJson`, `markAllAsRead`, `revertRead`), `#requires-action-container`, `.evaluations .list a.item` (předmět, datum, známka, váha v title), `.trends .column` (výška v %), rozvrh, `.week-overview .day` (stav ve třídě a title), `.attendance-summary td`, `.achievements .achievement-container`.
- Nová zpráva: formulář `#frm-messageComposer-form` (multipart) – `recipients[]` (vícenásobný výběr se všemi povolenými příjemci), `subject`, `content` (HTML), `file1`–`file5` (max. 20 MB), skryté `token_form`, `editorStatus`, `_do`, tlačítko `_submit`. Odpověď má pevného příjemce, předvyplněný předmět i citaci a vlastní `action`.
- Po delší pauze vrátil server na první požadavky krátce 500; za chvíli tytéž adresy fungovaly.

## Struktura souborů

```
lib/core/session/edoo_client.dart      – act(), postMultipart(), opakování po 5xx
lib/features/inbox/inbox_models.dart, inbox_parser.dart, inbox_repository.dart,
                   inbox_screen.dart, inbox_tile.dart
lib/features/detail/detail_models.dart, detail_parser.dart, detail_screen.dart,
                    rich_text.dart
lib/features/dashboard/dashboard_models.dart, dashboard_parser.dart,
                       dashboard_screen.dart, dashboard_cards.dart
lib/features/compose/compose_form.dart, compose_controller.dart, compose_screen.dart,
                     recipients_picker.dart, draft_store.dart
test/fixtures/synthetic/*.html         – ručně psané vzorky
```

---

### Task 1: Síť pro zápisové akce

**Files:** Modify `lib/core/session/edoo_client.dart`, `network_error.dart`; Test `test/core/session/edoo_client_test.dart`

**Interfaces — Produces:**
- `Future<String> act(String pathAndQuery)` – GET s `do=`, bez opakování, vrací výslednou stránku
- `Future<String> postMultipart(String action, Map<String, List<String>> fields, List<({String name, File file})> files)` – bez opakování; vyhodí `SessionExpiredException` při návratu na přihlášení
- `class UncertainResultException` – spojení spadlo až po odeslání; akce se mohla provést
- `getHtml`: odpověď 5xx se po pauze jednou zopakuje

- [ ] **Step 1: Failing testy:** `act` při chybě spojení zavolá server právě jednou a vyhodí `UncertainResultException`; `getHtml` po 500 a pak 200 vrátí obsah, po dvou 500 vyhodí chybu, která není offline; `postMultipart` pošle opakované pole `recipients[]` dvakrát a soubor pod `file1`; přesměrování na `/user/login` → `SessionExpiredException`.
- [ ] **Step 2:** FAIL → **Step 3:** implementovat → **Step 4:** PASS → **Step 5: Commit** `feat: zapisove akce v klientovi`.

### Task 2: Schránka – model a parser

**Files:** Create `lib/features/inbox/inbox_models.dart`, `inbox_parser.dart`, `test/fixtures/synthetic/inbox.html`; Test `test/features/inbox/inbox_parser_test.dart`

**Interfaces — Produces:**
- `enum InboxKind { message, assignment, exam, evaluation, event, other }`
- `class InboxItem { String objectId; String objectTable; InboxKind kind; String title; String typeLabel; String? due; String preview; String sender; DateTime? createdAt; String href; bool unread; bool starred; String? replyHref; }` + JSON, `copyWith({bool? unread, bool? starred})`, `String get key => '$objectTable:$objectId'`
- `List<InboxItem> parseInbox(String html)` – `FormatException`, když chybí `#inbox-grid`

- [ ] **Step 1: Failing testy** na vzorku s jednou položkou každého druhu, jednou nepřečtenou, nápovědou a oznámením o archivaci: počet = 6 (nápověda a oznámení se nepočítají); zpráva má název, odesílatele, `createdAt == DateTime(2026,11,23,10,17)`, náhled a `replyHref`; písemka má `due` a `objectTable 'datatemplate.assignment'`; neznámý druh → `other`; prázdná schránka → `[]`; JSON tam a zpět.
- [ ] **Step 2:** FAIL → **Step 3:** implementovat → **Step 4:** PASS → **Step 5: Commit** `feat: parser schranky`.

### Task 3: Univerzální detail

**Files:** Create `lib/features/detail/*`, `test/fixtures/synthetic/detail_{message,event}.html`; Modify `lib/features/shell/native_routes.dart`; Test `test/features/detail/{detail_parser,rich_text}_test.dart`

**Interfaces — Produces:**
- `class DetailPage { String heading; String title; List<DetailRow> rows; List<DetailFile> files; String? replyHref; }`, `class DetailRow { String label; String? text; String? html; String? href; }`, `class DetailFile { String name; Uri url; }`
- `DetailPage parseDetail(String html)` – `FormatException` bez `.ft_row`; vynechá prázdné hodnoty „—“ a řádek překladu
- `class RichHtml extends StatelessWidget { RichHtml(String html, {void Function(Uri) onLink}) }` – umí `p br strong b em i u a ul ol li h1–h4 img blockquote`, ostatní značky vykreslí jako text
- cesty `/messages/detail`, `/timetable/detail`, `/exams/detail`, `/assignments/detail`, `/evaluation/detail` → `DetailScreen(path)`; klíč cache `detail:<cesta>`; když parser selže, otevře se `FallbackPage`

- [ ] **Step 1: Failing testy:** detail zprávy: název, text jako `html`, odesílatel; akce: datum „22. 12., od 8:15 do 12:05“ a 1 soubor; bez `.ft_row` → `FormatException`. `RichHtml`: tučné písmo a odrážky; `<script>` a `<style>` se nezobrazí; odkaz `javascript:` není klepnutelný; tabulka se vypíše jako text; bez výjimky na šířce 375 px se slovem o 300 znacích.
- [ ] **Step 2:** FAIL → **Step 3:** implementovat. Soubor se stáhne přes `EdooClient.download` a otevře (Android `openFile`, Windows výchozí aplikací, jen přípony dokumentů a obrázků; jinak uložit do Stažených). → **Step 4:** PASS → **Step 5: Commit** `feat: nativni detail zprav, akci, pisemek a ukolu`.

### Task 4: Schránka – obrazovka a akce

**Files:** Create `inbox_repository.dart`, `inbox_screen.dart`, `inbox_tile.dart`; Modify `native_routes.dart`; Test `test/features/inbox/{inbox_repository,inbox_screen}_test.dart`

**Interfaces:**
- Consumes: `parseInbox`, `EdooClient.act`, `CachedResource.put`
- Produces: `class InboxRepository { CachedResource<List<InboxItem>> received, archive, sent; Future<void> archiveItem(InboxItem); Future<void> unarchive(InboxItem); Future<void> star(InboxItem, bool); Future<void> markAllRead(); void markReadLocally(InboxItem); }`

- [ ] **Step 1: Failing testy:** `archiveItem` položku hned odebere a zavolá přesně adresu z průzkumu; při chybě se vrátí na původní místo a chyba se předá dál; `star` mění příznak hned; dvě akce za sebou se nepřepíší navzájem. Widget: filtr „Písemky“ ukáže jen písemky a počet; hledání podle názvu i odesílatele; potažení → „Archivováno · Vrátit zpět“ a vrácení funguje; na 375 px bez přetečení; prázdný filtr → „Nic tu není“.
- [ ] **Step 2:** FAIL → **Step 3:** implementovat.
  - Nahoře přepínač Přijaté / Odeslané / Archiv, pod ním posuvné filtry s počty (Vše, Nepřečtené, Zprávy, Úkoly, Písemky, Hodnocení, Události) a hledání.
  - Řádek: ikona druhu v barvě, název (nepřečtený tučně s tečkou), odesílatel · datum, náhled na jeden řádek; připnuté nahoře.
  - Menu položky: Odpovědět, Připnout/Odepnout, Archivovat. Vpravo nahoře „Vše je přečtené“ s potvrzením.
- [ ] **Step 4:** PASS → **Step 5: Ověření na živém účtu** (vratné): archivovat a vrátit jednu starou položku, připnout a odepnout; porovnat s webem. Zjistit, jestli otevření detailu označí položku jako přečtenou, a zapsat do ledgeru.
- [ ] **Step 6: Commit** `feat: nativni schranka`.

### Task 5: Přehled – parser

**Files:** Create `dashboard_models.dart`, `dashboard_parser.dart`, `test/fixtures/synthetic/dashboard.html`; Test `test/features/dashboard/dashboard_parser_test.dart`

**Interfaces — Produces:**
- `class Dashboard { List<NewsItem> unread; int unreadCount; List<NewsItem> requiresAction; List<RecentGrade> grades; List<double> trends; AttendanceSummary? attendance; List<Achievement> achievements; }` + JSON
- `NewsItem {title, subtitle, href, kind, markReadHref?}`, `RecentGrade {code, date, raw, weight?, summary, href}`, `AttendanceSummary {List<({String label, DayPresence state, String note})> week; List<({String label, int count})> totals}`, `enum DayPresence { present, absent, event, notRecorded, unknown }`, `Achievement {name, date, tier, xp?, description}`
- `Dashboard parseDashboard(String html)` – chybějící box = prázdný seznam nebo null; `FormatException` jen když není přihlášená stránka

- [ ] **Step 1: Failing testy:** vzorek se všemi boxy; vzorek jen s menu → vše prázdné bez výjimky; známky „1-“ a „2+“ zůstanou v `raw`; relativní odkaz `exams/detail?…` → `/exams/detail?…`; výška trendu 80 % → 0.8; JSON tam a zpět.
- [ ] **Step 2:** FAIL → **Step 3:** implementovat → **Step 4:** PASS → **Step 5: Commit** `feat: parser prehledu`.

### Task 6: Přehled – obrazovka

**Files:** Create `dashboard_screen.dart`, `dashboard_cards.dart`; Modify `native_routes.dart` (`/`), `menu_provider.dart` (menu i přehled z jednoho stažení `/`), `lib/features/preload.dart`; Test `test/features/dashboard/dashboard_screen_test.dart`

- [ ] **Step 1: Failing testy:** všechny karty na 375 i 1280 px bez přetečení; prázdný box se nevykreslí, místo nepřečtených „Vše je přečtené“; klepnutí na známku otevře detail; „Rozvrh dnes“ ukáže hodiny dneška z `TimetableRepository`, o víkendu a po poslední hodině příští školní den; `/` se při startu stáhne jednou, ne dvakrát.
- [ ] **Step 2:** FAIL → **Step 3:** implementovat. Pořadí jako na webu: Nepřečtené a K vyřízení (vedle sebe na šířce ≥ 700 px, jinak pod sebou) → Poslední známky (vodorovný pás, nejnovější vpravo) s Trendy → Rozvrh dnes → Docházka → Odznaky. Nadpis karty vede do příslušné záložky.
- [ ] **Step 4:** PASS → **Step 5: Commit** `feat: nativni prehled`.

### Task 7: Psaní zpráv a odpovědí

**Files:** Create `lib/features/compose/*`, `test/fixtures/synthetic/compose_{new,reply}.html`; Modify `pubspec.yaml` (`file_picker`), `native_routes.dart` (`/messages/new`, `/messages/reply`); Test `test/features/compose/{compose_form,compose_controller,compose_screen}_test.dart`

**Interfaces — Produces:**
- `class ComposeForm { String action; Map<String, String> hidden; List<Recipient> options; String? fixedRecipient; String subject; String quoteHtml; int maxFiles; int maxFileBytes; }`, `Recipient {id, name, note}`, `ComposeForm parseCompose(String html)`
- `String textToHtml(String text, String quoteHtml)` – odstavce a konce řádků, vše ostatní escapované
- `class ComposeController extends Notifier<ComposeState>` – `load`, `send`, stavy `editing | sending | sent | uncertain | failed`
- `class DraftStore` – rozepsaný text v `SharedPreferences`, smaže se po odeslání a při odhlášení

- [ ] **Step 1: Failing testy:** formulář nové zprávy (příjemci, token) a odpovědi (pevný příjemce, předmět, citace); `textToHtml('a <b>\n\nc', '')` nepustí značku ven; `send` pošle všechna skrytá pole, vybrané příjemce, předmět, obsah a soubory právě jednou; bez příjemce, předmětu nebo textu tlačítko neodešle; soubor nad limit se odmítne s hláškou; výpadek → `uncertain`, text zůstane, druhý požadavek neodejde; vypršení → `editing` s novým tokenem a původním textem; úspěch → koncept smazán.
- [ ] **Step 2:** FAIL → **Step 3:** implementovat. Příjemci jako štítky s hledáním podle jména i předmětu. Před odesláním potvrzení „Odeslat zprávu: <příjemci>?“. Odpověď ukazuje citaci sbalenou.
- [ ] **Step 4:** PASS → **Step 5: Commit** `feat: psani zprav a odpovedi`. Naostro odešle první zprávu uživatel.

### Task 8: Dokončení

- [ ] **Step 1:** Přednačítání: menu a Přehled → rozvrh → hodnocení → schránka → týdny. Odhlášení smaže i koncepty a detaily.
- [ ] **Step 2:** Ověřit na Windows proti webu: počty ve filtrech, pořadí a údaje na Přehledu, detail každého druhu, světlý i tmavý motiv.
- [ ] **Step 3:** Aktualizovat README (funkce, architektura), verze `0.2.0`, vydat `v0.2.0-beta.1`.
- [ ] **Step 4:** Uživatel na telefonu: přečíst zprávu, otevřít přílohu, archivovat a vrátit, odeslat zprávu.
- [ ] **Step 5:** Závěrečná nezávislá kontrola celé změny, opravy, vydání `v0.2.0`.
