# Numer dzwoniącego na iPhone’a

Osobna aplikacja Flutter na iOS. W aplikacji można dodać, zmienić lub usunąć numer i jego etykietę. Po włączeniu rozszerzenia CallKit iPhone pokazuje etykietę na ekranie połączenia, jeśli numer pasuje do wpisu. Kontakty telefonu mają pierwszeństwo. Aplikacja nie otrzymuje numeru przychodzącego połączenia ani nie prowadzi historii połączeń.

## Kompilacja i instalacja

Wymagany jest Mac z Xcode, Flutter 3.38.9 lub nowszy i iPhone z iOS 13.4 lub nowszym. Do podpisania obu celów potrzebny jest zespół Apple Developer z obsługą App Groups.

1. Na Macu, z katalogu projektu, uruchom `flutter pub get` i otwórz `ios/Runner.xcworkspace` w Xcode.
2. W projekcie **Runner**, w **Build Settings** na poziomie projektu, są ustawienia `CALLER_ID_BUNDLE_ID` i `CALLER_ID_APP_GROUP`. Domyślnie aplikacja używa `pl.marek.callerid`, rozszerzenie `pl.marek.callerid.CallDirectory`, a wspólna grupa to `group.pl.marek.callerid`. Jeśli identyfikatory są zajęte, zmień `CALLER_ID_BUNDLE_ID` przed rejestracją.
3. Na koncie Apple Developer zarejestruj grupę App Groups i przypisz ją do identyfikatorów aplikacji oraz rozszerzenia. W Xcode w **Signing & Capabilities** wybierz ten sam zespół z automatycznym podpisywaniem w celach **Runner** i **CallDirectory**. Oba cele muszą mieć uprawnienia do tej samej grupy.
4. Podłącz i odblokuj iPhone’a. Jeśli system tego wymaga, zaufaj komputerowi i włącz tryb deweloperski. W Xcode wybierz schemat **Runner** i swojego iPhone’a, po czym kliknij **Run**.

## Instalacja z artefaktu GitHub Actions

Workflow **iOS build** kompiluje projekt, gdy w katalogu głównym repozytorium jest plik `.build`. Na gałęzi `main` może też wyeksportować podpisaną wersję Ad Hoc. Zarejestruj iPhone’a w Apple Developer i utwórz dwa profile Ad Hoc. W obu wybierz tego samego iPhone’a, ten sam certyfikat Apple Distribution i włącz grupę `group.pl.marek.callerid` dla obu identyfikatorów aplikacji.

W repozytorium otwórz **Settings → Secrets and variables → Actions** i dodaj poniższe sekrety. Pliki można zakodować poleceniem `base64 < nazwa-pliku`.

| Sekret | Wartość |
|---|---|
| `IOS_DISTRIBUTION_P12_BASE64` | Certyfikat Apple Distribution z kluczem prywatnym, wyeksportowany jako plik `.p12` i zakodowany w Base64 |
| `IOS_DISTRIBUTION_P12_PASSWORD` | Hasło eksportu pliku `.p12` |
| `IOS_RUNNER_PROFILE_BASE64` | Profil `pl.marek.callerid` zakodowany w Base64 |
| `IOS_CALL_DIRECTORY_PROFILE_BASE64` | Profil `pl.marek.callerid.CallDirectory` zakodowany w Base64 |

W **Actions → iOS build → Run workflow** wybierz `main`. Po udanym przebiegu otwórz **Releases**, wybierz wydanie testowe `ios-ad-hoc-<numer>` i pobierz `caller-id.ipa` z sekcji **Assets**. Zainstaluj plik na zarejestrowanym iPhonie przez Device Hub lub Apple Configurator.

## Sprawdzenie identyfikacji

1. Dodaj etykietę dla numeru spoza Kontaktów, podając numer międzynarodowy z plusem i kodem kraju, np. `+48 123 456 789`.
2. W aplikacji wybierz **Ustawienia identyfikacji** i włącz **Numer dzwoniącego** w ustawieniach telefonu.
3. Zadzwoń z dodanego numeru na iPhone’a i sprawdź etykietę na ekranie połączenia. Po zmianie lub usunięciu etykiety ponów próbę. Przycisk **Odśwież identyfikację** pozwala ponowić wczytanie listy przez iOS.

[Konfiguracja Flutter na iOS](https://docs.flutter.dev/platform-integration/ios/setup) · [Konfiguracja App Groups](https://developer.apple.com/documentation/xcode/configuring-app-groups) · [CallKit](https://developer.apple.com/documentation/callkit/identifying-and-blocking-calls)
