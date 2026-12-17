# Edoo Klient

Rychlý klient pro školní systém Edookit pro **Android (APK)** a **Windows (EXE)**: tmavý i světlý motiv, okamžité zobrazení z cache, přednačítání rozvrhu a kalkulačka průměru známek.

> **Neoficiální klient, bez vazby na Edookit s.r.o.** Aplikace jen zobrazuje stránky tvé školy jiným způsobem. Přihlašuješ se přímo přes Plus4U ve vestavěném okně a aplikace tvoje heslo ani 2FA kód nikdy nevidí.

## Stažení

Hotové soubory jsou v sekci [Releases](../../releases):

- `edoo-klient-<verze>.apk` – Android
- `edoo-klient-<verze>-windows.zip` – Windows (rozbal a spusť `edoo_klient.exe`)

## První spuštění

1. Zkontroluj adresu školy (výchozí `sos-nmor.edookit.net`).
2. Klepni na **Přihlásit přes Plus4U** a přihlas se jako na webu, včetně 2FA.
3. Hotovo. Data se načtou na pozadí a příště se zobrazí okamžitě.

## Vývoj

```
flutter pub get
flutter test
flutter run -d windows
```

Písmo Source Sans 3 © Adobe, licence SIL OFL (`assets/fonts/OFL.txt`).
