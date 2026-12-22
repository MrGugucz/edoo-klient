<div align="center">

# Edoo Klient

**Neoficiální rychlý klient školního systému Edookit pro Android a Windows.**

[![CI](https://github.com/MrGugucz/edoo-klient/actions/workflows/ci.yml/badge.svg)](https://github.com/MrGugucz/edoo-klient/actions/workflows/ci.yml)
[![Nejnovější verze](https://img.shields.io/github/v/release/MrGugucz/edoo-klient?include_prereleases&label=verze)](https://github.com/MrGugucz/edoo-klient/releases)
![Platformy: Android | Windows](https://img.shields.io/badge/platformy-Android%20%7C%20Windows-3DDC84)
![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white)

[Stáhnout](https://github.com/MrGugucz/edoo-klient/releases) ·
[První spuštění](#první-spuštění) ·
[Soukromí a bezpečnost](#soukromí-a-bezpečnost) ·
[Vývoj](#vývoj)

</div>

---

Webové rozhraní Edookitu načítá každou stránku znovu, nemá tmavý režim a k důležitým údajům
(například vahám známek) se je potřeba proklikat. Edoo Klient zobrazuje stejná data ve vlastním
nativním rozhraní: **okamžitě z cache**, s tichou obnovou na pozadí a přednačtenými týdny rozvrhu.

> [!NOTE]
> Jde o **neoficiální** aplikaci, která není nijak spojena se společností Edookit s.r.o.
> Aplikace pouze jinak zobrazuje stránky vaší školy, ke kterým máte přístup i na webu.

## Funkce

- **Přehled** – nepřečtené, co je potřeba vyřídit, poslední známky, rozvrh na dnešek,
  docházka a odznaky na jedné obrazovce.
- **Schránka** – filtry s počty, hledání, archivace potažením a připnutí. Zprávy, akce, písemky
  i úkoly mají vlastní detail včetně příloh.
- **Psaní zpráv a odpovědí** s formátováním a přílohami. Rozepsaný text zůstane uložený
  a zpráva se nikdy neodešle dvakrát.
- **Rozvrh** – týdenní mřížka i denní pohled, změny a zrušené hodiny, detail hodiny
  (učitel, učebna, učivo) bez dalšího načítání. Týdny až do konce školního roku se
  přednačítají na pozadí.
- **Hodnocení** – výpis všech známek včetně vah a přehled po předmětech s váženým průměrem.
- **Kalkulačka průměru** – přidejte si hypotetické známky a hned uvidíte, jak se změní průměr.
  Počítá stejným vzorcem jako Edookit.
- **Okamžité zobrazení** – vše se ukazuje z cache a obnovuje na pozadí
  (stale-while-revalidate).
- **Funguje i bez připojení** – ukáže naposledy stažená data a kdy se stáhla.
- **Přihlášení se obnovuje samo**, dokud si vás Plus4U pamatuje.
- **Automatické aktualizace** – nová verze se nabídne přímo v aplikaci.
- **Světlý a tmavý motiv**, nebo podle systému.
- **Všechny ostatní sekce** Edookitu jsou dostupné přes záložku *Více* – zatím jako původní
  stránka školy upravená do vzhledu aplikace (včetně tmavého motivu).

## Stažení

Hotové soubory jsou v sekci [Releases](https://github.com/MrGugucz/edoo-klient/releases):

| Platforma | Soubor | Instalace |
|-----------|--------|-----------|
| Android | `edoo-klient-<verze>.apk` | Otevřete soubor v telefonu a povolte instalaci z neznámých zdrojů. |
| Windows 10/11 | `edoo-klient-<verze>-setup.exe` | Spusťte instalátor, práva správce nejsou potřeba. |
| Windows bez instalace | `edoo-klient-<verze>-windows.zip` | Rozbalte a spusťte `edoo_klient.exe`. |

> [!TIP]
> Aplikace pro Windows nemá placený podpisový certifikát, proto se při prvním spuštění může
> objevit varování SmartScreen. Pokračujte přes **Další informace → Přesto spustit**.

### Aktualizace

Aplikace jednou denně zkontroluje vydání na GitHubu a novou verzi nabídne dole na obrazovce;
ručně to jde v *Více → Nastavení aplikace → Zkontrolovat aktualizace*. Stažený soubor se před
instalací ověří podle otisku SHA-256. Na Androidu je při první aktualizaci potřeba povolit
instalaci z této aplikace. Předběžné verze se nabízejí jen těm, kdo předběžnou verzi používají.

## První spuštění

1. Zkontrolujte adresu školy (výchozí je `sos-nmor.edookit.net`).
2. Klepněte na **Přihlásit přes Plus4U** a přihlaste se stejně jako na webu, včetně dvoufázového ověření.
3. Hotovo. Data se načtou na pozadí a při příštím spuštění se zobrazí okamžitě.

## Soukromí a bezpečnost

- Přihlášení probíhá **přímo na stránkách Plus4U** ve vestavěném prohlížeči. Aplikace vaše heslo
  ani ověřovací kód nikdy nevidí – převezme pouze přihlašovací cookies vaší školy.
- Cookies se ukládají **šifrovaně** v zabezpečeném úložišti systému.
- Aplikace sama **neposílá žádnou telemetrii**; rozvrh a hodnocení stahuje přímo ze serveru vaší školy
  a kvůli aktualizacím se ptá GitHubu na seznam vydání.
  Sekce zobrazené jako původní stránka Edookitu ale načítají i služby, které používá samotný web
  (např. Google Analytics a Firebase), stejně jako v prohlížeči.
- Přihlášení udržuje stejným způsobem jako web a při odhlášení session na serveru ukončí.

## Nastavení

| Volba | Popis |
|-------|-------|
| Motiv | Podle systému / Světlý / Tmavý |
| Přednačítat i na mobilních datech | Vypnuto = data se dopředu stahují jen na Wi-Fi |
| Zkontrolovat aktualizace | Ukáže nainstalovanou verzi a vyhledá novější |
| Smazat uložená data | Vymaže cache; přihlášení zůstane |
| Záznam chyb | Technický log, který lze zkopírovat a přiložit k nahlášení problému |

## Vývoj

Potřebujete [Flutter](https://docs.flutter.dev/get-started/install) (stable) a pro sestavení
pro Windows Visual Studio s úlohou *Vývoj desktopových aplikací v C++*.

```powershell
flutter pub get
flutter test
flutter run -d windows
```

### Architektura

| Cesta | Popis |
|-------|-------|
| `lib/core/session/` | HTTP klient, šifrované cookies a udržování přihlášení |
| `lib/core/sync/` | cache, sériová fronta požadavků a stale-while-revalidate |
| `lib/features/login/` | přihlášení přes Plus4U ve webview |
| `lib/features/timetable/` | parser a obrazovky rozvrhu |
| `lib/features/grades/` | parser hodnocení, vážený průměr a kalkulačka |
| `lib/features/dashboard/` | Přehled |
| `lib/features/inbox/`, `detail/` | Schránka, její akce a detaily položek |
| `lib/features/compose/` | psaní zpráv a odpovědí |
| `lib/features/update/` | kontrola, ověření a instalace nové verze |
| `lib/features/shell/` | navigace, menu *Více* a záložní zobrazení webu |
| `test/` | jednotkové testy parserů, cache a session nad anonymizovanými vzorky HTML |
| `docs/` | návrh a plán vývoje |

Edookit nemá veřejné API, aplikace proto stahuje HTML stránky a parsuje je. Přepínání týdnů
v rozvrhu je na serveru stavové, a proto se týdny stahují sériově přes jednu frontu
a po přednačtení se filtr vždy vrátí na aktuální týden – web tak uživateli ukazuje to, co čeká.

### Vydání nové verze

GitHub Actions sestaví APK, Windows instalátor a ZIP a vytvoří release po pushnutí tagu `v*`
(tag s pomlčkou, např. `v0.2.0-beta`, vyjde jako předběžná verze):

```powershell
git tag v0.2.0
git push origin v0.2.0
```

Pro podepsané APK jsou potřeba secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_STORE_PASSWORD`,
`ANDROID_KEY_PASSWORD` a `ANDROID_KEY_ALIAS`; bez nich se APK podepíše ladicím klíčem.

## Poděkování

Písmo [Source Sans 3](https://github.com/adobe-fonts/source-sans) © Adobe, licence SIL Open Font
License ([`assets/fonts/OFL.txt`](assets/fonts/OFL.txt)).

*Názvy Edookit a Plus4U patří jejich vlastníkům. Tento projekt s nimi není nijak spojen.*
