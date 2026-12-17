# Edookit klient – design

Datum: 2026-12-17
Stav: ke schválení

## Záměr a proč

Neoficiální klient školního systému Edookit (výchozí škola `https://sos-nmor.edookit.net`) jako **APK pro Android a EXE pro Windows**, sestavovaný na GitHubu. Důvod: web Edookitu je pomalý (každá stránka 0,3–0,9 s, 50–600 KB HTML, kolečko načítání při každém kliknutí), nemá tmavý režim a na důležité údaje (váhy známek) je potřeba se hluboko proklikávat. Aplikace má působit okamžitě: nic se nečeká, vše je přednačtené a v cache.

Uživatel: žák (autor zadání), případně spolužáci a žáci jiných škol na Edookitu.

## Cíle

1. **Přestavět úplně všechny sekce** Edookitu do vlastního nativního UI (Flutter) – ne zobrazovat původní stránky.
2. **Vzhled co nejvěrnější Edookitu** (písmo Source Sans Pro, modré akcenty, karty, barevné známky, budíky průměru, mřížka rozvrhu), převedený do světlého i tmavého motivu.
3. **Motiv:** světlý / tmavý / podle systému – přepínač v nastavení aplikace. Výchozí: podle systému.
4. **Žádné kolečko načítání** kromě úplně prvního spuštění. Vše se zobrazí okamžitě z cache, na pozadí se tiše obnoví (stale-while-revalidate), změny se jemně prolnou. Malý nenápadný indikátor obnovy nahoře + pull-to-refresh.
5. **Přednačítání na pozadí** všech sekcí a postupně týdnů rozvrhu.
6. **Přihlášení přes Plus4U ve webview včetně 2FA.** Aplikace heslo ani 2FA kód nikdy nevidí – převezme jen cookies session.
7. **Navigace:** levé menu zmizí. Spodní lišta: **Přehled · Rozvrh · Hodnocení · Schránka · Více**. „Více“ obsahuje všechny ostatní sekce ve stejném pořadí a se stejnými ikonami jako menu Edookitu, plus Nastavení aplikace a Odhlásit.
8. **Kalkulačka průměru** v sekci Hodnocení → Hodnocení po předmětech (viz níže).
9. **Animace:** jemné – posuvné přechody mezi záložkami, rozbalení karet, prolnutí obnovených dat, posun týdnů v rozvrhu tahem.
10. **Build na GitHubu:** GitHub Actions sestaví APK i EXE a přiloží je k GitHub Release.

## Ne-cíle

- Push notifikace.
- Rodičovský účet s výběrem dítěte (parametr `studentToShow` existuje, ale nyní se neřeší).
- iOS, macOS, web.
- Učitelské funkce.

## Anti-cíle (selhání, i kdyby to technicky fungovalo)

- Kolečko / prázdná obrazovka při běžném přepínání sekcí nebo týdnů.
- Aplikace ukládá nebo vidí heslo / 2FA kód.
- Přednačítání rozhodí uživateli web (např. web pak ukazuje jiný týden rozvrhu).
- Změna HTML na straně Edookitu způsobí pád nebo prázdnou sekci bez cesty dál.
- Kalkulačka počítá jinak než Edookit.

## Omezení a zjištění z průzkumu (ověřeno na živém účtu)

### Server
- Edookit je server-renderovaná aplikace (PHP/Nette, jQuery, `nette.ajax`). **Žádné JSON API.** Požadavky s `X-Requested-With: XMLHttpRequest` vrací také celou HTML stránku. Data se tedy získávají stažením HTML a parsováním.
- Session cookie je httpOnly (z JS na stránce není vidět; viditelná je jen `uu.app.csrf` a Google Analytics). Klient musí převzít **všechny cookies domény školy** z cookie manageru webview.
- Web pravidelně volá `POST /oidc/extendSession` (200 OK) – udržování přihlášení. Aplikace musí dělat totéž, dokud běží.
- Přihlášení: Plus4U (OIDC, `uuidentity.plus4u.net`), stránka `/settings/idm` = „Přihlašování Plus4U“. Odhlášení: `/user/logout`.
- Změna školního roku: `/?mainMenu-termSelector-new=<id>&do=mainMenu-termSelector-change` (stavové, ukládá se v session; ID roků jsou v menu, např. 138 = 2026/27).

### Rozvrh (nejdůležitější pro rychlost)
- `/timetable/` – týdenní mřížka. Jedna stránka (~140–240 KB, ~0,35 s) obsahuje **všechno včetně detailu každé hodiny** (předmět, skupina, učitel, učebna, učivo, zrušeno/suplováno) – detail se otevírá z předrenderovaného okna, bez dalšího požadavku.
- Dlaždice: `a.lesson` s `name=<lessonId>`, vnořený `span[data-lesson-id][data-day="2026_12_16"]`, oranžový okraj `#ea8400` = změna, text „Zrušeno“ = zrušená hodina, časy v hlavičce sloupců („1. 07:30–08:15“…).
- **Přepínání týdnů je stavové a relativní:** `/timetable/?familyTimetable-value=<±dny>&do=familyTimetable-changeFilter` posune filtr uložený v session o daný počet dní (ověřeno: +7, +7, +35, −70). `/timetable/?do=familyTimetable-resetFilter` vrátí na aktuální týden. Nadpis týdne: „Týden od 14. 12. do 20. 12.“.
- Důsledek: týdny se **nesmí stahovat paralelně**. Přednačítání musí jít sériově přes jednu frontu, každá odpověď se ověří podle nadpisu týdne, a na konci se vždy zavolá reset, aby web uživatele ukazoval aktuální týden.
- Události: `/timetable/upcoming`, `/timetable/archive` (seznamy), detail `/timetable/detail?event=<id>`. PDF: `/timetable/pdf?personId=…&range=…`.

### Hodnocení
- `/evaluation/listing` (Výpis hodnocení) obsahuje **všechny známky jedné stránkou**, každá jako `ul.table_row`:
  - `.c1 a` = předmět (odkaz `/courses/detail?courseId=…`), `.c1 .bold` = typ + téma, odkaz na detail `/evaluation/detail?evaluationId=…`
  - `.c2 span.evaluation span[title="Váha: 0.6"]` = známka + **váha v atributu title**
  - `.c3` = učitel, datum (`span[title="17. 12. 2026"]`)
  - Souhrnné (čtvrtletní/pololetní) známky: styl `font-size:140%;font-weight:bold;color:#ea8400`, bez váhy.
- Hodnoty: `1`–`5`, půlkové `1/2`, `2/3`… (= 1,5, 2,5…), `Nehodnoceno`, `N`, poznámka `nez.`. Váhy nalezené: 0.05, 0.1, 0.2, 0.4, 0.5, 0.6, 0.8, 1.
- `/evaluation/` (Hodnocení po předmětech): karty předmětů s budíkem průměru (`.eval_arc`, text průměru v `.arc`, stupnice v title: „5: Hůře než 4.5, 4: Lépe než 4.5, …“), docházka v %, učitel. Známky zde mají title „<téma>, Váha: 0.4“.
- **Vzorec ověřen** (ČJL = 1,57): vážený průměr Σ(známka·váha)/Σváha; půlkové = x,5; nezapočítávají se souhrnné (oranžové) známky, „Nehodnoceno“/„N“ a nehodnotitelné.
- Další: `/evaluation/trends`, `/evaluation/records` (chování), `/evaluation/overall` (celkové).

### Další sekce a zápisové akce
| Sekce | URL | Zápis |
|---|---|---|
| Hlavní panel | `/` | „vše přečtené“ `/?do=dashboard-whatsNew-markAllAsRead`, vrátit `…-revertRead` |
| Schránka | `/overview/updates`, `/overview/sent`, `/overview/archive` | archivovat/připnout/odepnout: GET odkazy `?updates-objectId=…&updates-objectTable=…&do=updates-archive|star|unstar|unarchive`, vše přečtené `?do=updates-markAllAsRead`, filtr „Zobrazit vše (0/132)“ |
| Nová zpráva | `/messages/new`, `/messages/addressees` | POST `recipients[]`, `subject`, `content` (rich text – Quill), `file1`–`file5` |
| Reagovat | `/messages/reply?kind=…&oid=…` | POST |
| Úkoly | `/assignments/`, `/assignments/archive` | formulář s checkboxy `assignments[u…]` (odškrtnutí) |
| Písemky | `/exams/`, `/exams/archive` | – |
| Materiály | `/materials/` | – |
| Red Monster kurzy | `/course-kit/my-courses` | – |
| Učivo | `/lesson-plans/`, `/lesson-plans/thematic-plans` | – |
| Aktivita | `/activity/` | – |
| Souhlasy | `/consents/`, `/consents/archive` | pravděpodobně udělení souhlasu (neověřeno – prázdné) |
| Předměty | `/courses/`, `/groups/`, `/courses/enroll` | zápis předmětů (formulář) |
| Odznaky | `/achievements/` | – |
| Docházka | `/attendance/`, `/attendance/excused`, `/attendance/stats`, `/attendance/family-overview` | omluvenka (formulář na `/attendance/excused`) |
| Portfolio | `/portfolios/` | – |
| Diskuze | `/discussions/` | neověřeno – prázdné |
| Nastavení | `/settings/preferences`, `/settings/idm`, `/settings/data-check` | e-mail, kanály upozornění |

Formuláře Nette obsahují skrytá pole (`_do`, případně token) – při odesílání je nutné nejdřív stáhnout stránku formuláře a odeslat všechna skrytá pole spolu s vyplněnými.

**Prázdné sekce:** u testovacího účtu jsou nyní prázdné Materiály, Aktivita, Tematické plány, Souhlasy, Portfolio, Diskuze, Chování, Neomluvené absence, Zápis předmětů. Jejich naplněnou podobu nelze nyní ověřit.

## Přístupy (zvažované)

1. **Flutter – zvoleno.** Jeden kód pro Android i Windows, plně vlastní UI s 60 FPS animacemi, webview s cookie managerem na obou platformách (Android WebView, Windows WebView2). Nevýhoda: větší EXE/APK než Tauri.
2. **Tauri 2** – menší EXE, UI jako web (snadné napodobit Edookit). Zamítnuto: Android podpora je mladší a převzetí httpOnly cookies z webview na Androidu je křehké – a to je nejrizikovější část projektu.
3. **Kotlin Compose Multiplatform** – skvělé na Androidu, ale EXE musí nést JVM (stovky MB) a login webview na Windows je slabý. Zamítnuto.

Dále zvažováno: přestavět jen hlavní sekce a zbytek zobrazovat jako upravenou původní stránku. **Zamítnuto uživatelem** – přestavět se má vše. Původní stránka (v tmavém motivu, bez levého menu) slouží jen jako **pojistka**, když parser stránce nerozumí.

## Rozhodnutí uživatele

- Přestavět úplně vše, nativně.
- Flutter.
- Motiv světlý / tmavý / systém, samostatné nastavení.
- Kalkulačka průměru v Hodnocení → Hodnocení po předmětech.
- Rozvrh musí být rychlý a postupně se přednačítat.
- Žádné zbytečné načítání.
- Spodní lišta Přehled · Rozvrh · Hodnocení · Schránka · Více (navrženo, bez námitek).

## Chování v detailu

### Přihlášení
1. Úvodní obrazovka (logo, adresa školy předvyplněná `sos-nmor.edookit.net`, tlačítko „Přihlásit přes Plus4U“).
2. Webview otevře `https://<škola>/` a nechá uživatele projít Plus4U včetně 2FA.
3. Jakmile webview dojde na stránku školy v přihlášeném stavu (je přítomno hlavní menu / odkaz `/user/logout`), aplikace převezme cookies domény školy, uloží je šifrovaně (secure storage) a webview zavře.
4. Pokud server kdykoli vrátí přihlašovací stránku nebo přesměruje na Plus4U, aplikace session obnoví: nejprve tiše (skrytý webview, Plus4U si často pamatuje přihlášení), pokud to nejde, ukáže přihlašovací webview znovu. Data v cache zůstávají vidět.
5. Při běhu aplikace volat `POST /oidc/extendSession` ve stejném intervalu jako web (zjistí builder z JS webu, jinak ~ každých 5 min).

### Cache a přednačítání
- Každá obrazovka má v lokální DB uložená poslední naparsovaná data + čas stažení. Zobrazení je vždy okamžité z cache; obnova běží na pozadí při otevření (pokud jsou data starší než krátký limit) a periodicky.
- Po startu: priorita Přehled → Rozvrh (aktuální týden) → Hodnocení (listing + po předmětech) → Schránka → ostatní sekce → další týdny rozvrhu.
- Týdny rozvrhu: aktuální, pak střídavě +1, −1, +2, +3, −2 … do +8 / −4; poté pomalu až do konce školního roku. Vše přes **jednu sériovou frontu** pro stavové požadavky (rozvrh, školní rok) – žádné paralelní stavové požadavky; na konci vždy reset filtru.
- Nestavové stránky lze stahovat paralelně, ale šetrně (max. ~3 souběžně), aby to nevypadalo jako útok na server.
- Při prvním spuštění bez cache: skeleton (obrysy karet), ne kolečko.
- Offline: zobrazí cache + malý štítek „offline, data z HH:MM“.

### Rozvrh
- Mřížka týdne věrná Edookitu (dny × hodiny, dlaždice se zkratkou předmětu, učitelem, učebnou, barevným označením změn a zrušení). Na úzkém displeji lze přepnout na denní pohled.
- Tah doleva/doprava = další/předchozí týden okamžitě z cache. Pokud týden v cache ještě není, předřadí se ve frontě a zobrazí skeleton.
- Klepnutí na hodinu = spodní panel s detailem (stejné údaje jako okno v Edookitu).
- Tlačítko „Aktuální týden“, události v samostatném seznamu (budoucí / proběhlé).

### Hodnocení po předmětech + kalkulačka
- Karty předmětů jako v Edookitu (název, učitel, docházka %, řádek známek, budík s průměrem).
- Klepnutí kartu rozbalí: seznam známek s **váhou, tématem, datem** (z `/evaluation/listing`), souhrnné známky odlišené oranžově.
- **„+ Přidat známku“:** známka 1–5 včetně půlek, váha z nabídky vah používaných v tomto předmětu (+ vlastní číslo). Vlastní známky odlišené barvou a ✕ pro smazání; ukládají se lokálně per předmět per pololetí, dokud je uživatel nesmaže.
- Klepnutím na skutečnou známku ji lze dočasně vyřadit z výpočtu („co kdyby“).
- Budík ukazuje skutečný průměr a vedle něj průměr s úpravami („1,57 → 1,82“). Výsledná známka podle stupnice předmětu (z title budíku).
- Výpočet musí dávat stejný výsledek jako Edookit pro všechny předměty bez úprav – to je akceptační test.

### Ostatní sekce
Každá sekce má vlastní nativní obrazovku podle tabulky výše. Pro sekce, které jsou teď prázdné (nelze ověřit strukturu), builder navrhne parser podle obdobných sekcí (seznamy `ul.table_row` s `.c1/.c2/.c3`). **Pojistka:** pokud parser selže nebo stránka obsahuje neznámou strukturu, zobrazí se původní HTML stránky v aplikaci s tmavým/světlým stylem a bez levého menu, s funkčními odkazy uvnitř aplikace. Selhání parseru se zaloguje (lokálně) pro pozdější opravu.

### Zápisové akce
Psaní zpráv (příjemci, předmět, formátovaný text, až 5 příloh), odpovědi, archivace/připnutí/vše přečtené ve schránce, odškrtnutí úkolů, omluvenky, zápis předmětů, nastavení upozornění, přepnutí školního roku. Akce se projeví v UI okamžitě (optimisticky) a při chybě se vrátí s hláškou.

### Nastavení aplikace (v „Více“)
Motiv (systém/světlý/tmavý), adresa školy, intenzita přednačítání (vypnout na mobilních datech – výchozí zapnuto), smazat cache, odhlásit (smaže cookies a cache).

## Rozhodnutí po kontrole (moje volby, uživatel může změnit)

- **Přístup k živému Edookitu:** stavitel (Claude v této session) má prohlížeč s přihlášeným účtem uživatele. Ukládá z něj vzorky HTML každé sekce jako testovací fixtures, anonymizované (jména, ID osob) před uložením do repozitáře. Referenční screenshoty bere tamtéž.
- **Testování zápisových akcí:** vratné akce (archivovat/vrátit, připnout/odepnout, vše přečtené/vrátit) testuje stavitel na živém účtu. Nevratné (odeslání zprávy, omluvenka, zápis předmětů, souhlas, odškrtnutí úkolu) se staví podle formulářů a testů na vzorcích HTML; naostro je zkouší uživatel sám.
- **Přednačítání a obnova běží jen při otevřené aplikaci** (v popředí a krátce po přechodu do pozadí) a při návratu do aplikace. Žádný WorkManager, služba ani tray – v souladu s ne-cílem „push notifikace“.
- **Průměr a pololetí:** zdrojem toho, které známky patří do aktuálního období, je `/evaluation/` (karta předmětu má sekci podle období, např. „1. pololetí 26/27“, a známky s title „<téma>, Váha: x“). `/evaluation/listing` jen doplňuje datum, učitele a odkaz na detail; párování podle `evaluationId`/tématu. Vlastní známky se váží k předmětu + období z této stránky.
- **Filtr týdne:** pravděpodobně uložen v session (Nette persistent state), takže vlastní cookie jar aplikace web v prohlížeči neovlivní. Stavitel to ověří; serializace a reset na konci zůstávají v každém případě.
- **Jiné školy:** v první verzi lze zadat adresu školy. Seznam sekcí v „Více“ se sestavuje z menu, které vrátí server dané školy (ne natvrdo pro sos-nmor); sekce, kterou škola nemá, se nezobrazí. Pro neznámou sekci platí pojistka (původní stránka).

## Build a distribuce
- **Veřejný** repozitář na GitHubu (rozhodnutí uživatele) – README uvede, že jde o neoficiálního klienta bez vazby na Edookit. GitHub Actions: na push tagu `v*` sestaví Android APK (release, podepsaný klíčem z GitHub Secrets) a Windows (zip s EXE; instalátor volitelný) a nahraje je do GitHub Release.
- Žádné školní údaje ani cookies v repozitáři.

## Ponecháno builderovi
- Konkrétní Flutter balíčky (webview s cookie managerem pro Android + Windows, HTTP klient, HTML parser, lokální DB, secure storage, state management).
- Struktura projektu, architektura parserů, testy parserů na uložených HTML vzorcích (vzorky anonymizovat).
- Přesné barvy tmavého motivu (odvodit z palety Edookitu), ikony (Edookit používá vlastní icon font `edoo-icon` – použít podobné, ne kopírovat).
- Přesné intervaly obnovy a interval `extendSession`.
- Detekce přihlášeného stavu ve webview.
- Pořadí implementace (doporučeno: přihlášení + síťová vrstva → rozvrh → hodnocení + kalkulačka → schránka → přehled → zbytek → build pipeline).
