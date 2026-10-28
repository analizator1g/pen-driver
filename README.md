# Pen Driver

<img src="Icon/AppIcon-1024.png" width="96" align="right">

Lekki sterownik dla tabletu **Wacom Intuos Pro M (PTH-651)** na macOS, działający bez oficjalnych sterowników Wacoma. Aplikacja siedzi w pasku menu, czyta tablet bezpośrednio przez HID i wysyła do systemu zdarzenia pióra (z naciskiem, pochyleniem i rozróżnieniem grot/gumka).

## Funkcje

- Ruch kursora, klik, podwójny klik, przeciąganie, nacisk (2048 poziomów) i pochylenie
- Przypisywanie akcji przyciskom pióra i gumce (prawy/środkowy/podwójny klik, przewijanie)
- Czułość grotu i stabilność stuknięcia
- Przewijanie piórem (prędkość, tylko przy dotyku)
- Mapowanie na wybrany ekran, zachowanie proporcji
- Orientacja tabletu (ExpressKeys po lewej / po prawej)
- Podgląd pióra na żywo, uruchamianie przy logowaniu

## Budowanie

Wymaga Xcode Command Line Tools.

```bash
./build.sh          # buduje build/Pen Driver.app
./build.sh install  # buduje, kopiuje do /Applications i uruchamia
```

Przy pierwszym uruchomieniu nadaj aplikacji uprawnienia w *Ustawienia systemowe → Prywatność i ochrona*: **Dostępność** i **Monitorowanie wejścia**.

Aplikacja jest podpisywana lokalnym certyfikatem `Pen Driver Local Signing` z pęku kluczy, żeby macOS nie kasował uprawnień po każdej przebudowie. Bez tego certyfikatu `build.sh` podpisze aplikację ad-hoc.

## Struktura

| Plik | Co robi |
|---|---|
| `Sources/Tablet.swift` | Format raportów tabletu (jak w linuksowym sterowniku `wacom`) |
| `Sources/HIDReader.swift` | Przełącza tablet w tryb Wacom i czyta raporty w osobnym wątku |
| `Sources/PenDriver.swift` | Zamienia raporty na zdarzenia myszy/tabletu macOS |
| `Sources/Settings.swift` | Ustawienia zapisywane w UserDefaults |
| `Sources/SettingsView.swift` | Okno ustawień (SwiftUI) |
| `Icon/make_icon.swift` | Generuje ikonę aplikacji |
| `Tools/hid_dump.swift` | Narzędzie diagnostyczne: zrzut surowych raportów HID |

Log działania: `~/Library/Logs/PenDriver.log`.
