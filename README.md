# FlowLink — Farming Simulator 25

**Verkable deine Höfe: konfiguriere pro Gebäude-Ausgang, was mit den Gütern passiert — der Rest fließt automatisch.**

FlowLink ist ein Logistik-Mod für den Landwirtschafts-Simulator 25 (GIANTS Engine 10),
inspiriert von *Distribution Redux*, aber mit einem **hybriden** Modell und einer
**nativen, eigenen Menü-Oberfläche**. Statt jede Route mühsam zu zeichnen, setzt du je
Ausgang einen Modus (und optional ein festes Ziel) — jede Spielstunde verteilt FlowLink
die Güter automatisch nach **Bedarf und Nähe**.

> Status: **funktionsfähige Beta** (Singleplayer getestet). Siehe [Roadmap](#roadmap--offene-punkte).

---

## Was es kann

- **Kein Route-Zeichnen.** Pro Gebäude-Output ein Modus:
  - **Behalten** – nichts tun (Standard)
  - **Verteilen** – an den nächsten Bedarfsträger liefern; optional an ein **fest gepinntes Ziel**
  - **Verkaufen** – Direktverkauf (Produktionen nativ; sonst zum Marktpreis)
  - **Lagern** – Überschuss in Silos schieben
  - **Verwerfen** – ersatzlos entfernen (für Güter ohne Marktwert, z.B. Schmutzwasser)
- **Bedarfs- & nähebasiert:** liefert an das nächstgelegene eigene Gebäude, das die Ware braucht.
- **Einstellbare Transport-Menge** (Liter/Stunde) pro Ausgang, plus globale Transportgebühr.
- **Verarbeitungsketten laufen automatisch:** in eine FlowLink-Kette eingebundene Produktionen
  werden automatisch eingeschaltet und mit Wasser versorgt (z.B. Wolle waschen → trocknen → pressen).
- **Funktioniert mit Basisspiel- UND Mod-Gebäuden** — FlowLink liest/schreibt die Storages
  zur Laufzeit, ohne die Gebäude zu verändern (keine Platzables, keine Abhängigkeiten).
- **Nur deine eigenen** Gebäude werden angezeigt und verlinkt.
- **Eigenes Vollbild-Menü** (Hotkey **O**) mit nativen GIANTS-Widgets — vier Reiter:
  Produktionen · Silos/Lager · Ställe · Einstellungen.

## Wie es funktioniert

Jede Spielstunde geht FlowLink jeden konfigurierten Ausgang durch und handelt je nach Modus.
Beim Verteilen wird bis zur eingestellten Menge/h an das **gepinnte Ziel** oder — automatisch —
an das **nächstgelegene** eigene Gebäude geliefert, das die Ware braucht.

```mermaid
flowchart TD
    A[Jede Spielstunde] --> B[Für jeden konfigurierten Ausgang]
    B --> C{Modus?}
    C -->|Behalten| Z[nichts tun]
    C -->|Verkaufen| S[Direktverkauf]
    C -->|Verteilen / Lagern| D[Ziel bestimmen:<br/>gepinnt oder nächster Bedarf]
    D --> E[Güter bewegen<br/>min. verfügbar / freier Platz / Menge-h]
    E --> F[Transportgebühr abbuchen]
```

Technisch werden pro Gebäudetyp die passenden Storages angesprochen — Produktion → `productionPoint.storage`,
Silo → `spec_silo.storages`, Stall → `getHusbandryFillLevel` / `addFood` / `addHusbandryFillLevelFromTool`,
Ballenlager → ganze Objekte aus `spec_objectStorage` entladen. Nur eigene Gebäude, server-autoritativ.

## Unterstützte Gebäude & Güter

| Typ | Als Quelle | Als Ziel |
|---|---|---|
| **Produktionen** (Basis + Mod, z.B. `extendedProductionPoint`) | alle Outputs | alle Inputs |
| **Factories** (Mod-Map-Produktionen) | Output-Fill-Types | Input-Fill-Types |
| **Silos / Lager** | alle Fill-Types | alle Fill-Types |
| **Ställe** | Milch, Gülle, Mist, **Wolle/Eier** (auch freistehende Paletten im Umkreis) | Futter (Heu, Silage, Gras, TMR), **Stroh/Einstreu**, Wasser |
| **Ballen-/Palettenlager** | entlädt ganze Ballen/Paletten (Liter) | — |
| **Misthaufen** | Mist | Mist |

*Beispiele:* Kuhstall → Molkerei → Laden · Getreidesilo → Mühle → Bäckerei ·
Stroh-Ballenlager → Kuhstall (Einstreu) · Heu-Ballenlager → Stall (Futter).

---

## Installation

**Spieler:** Den Ordner als ZIP `FS25_FlowLink.zip` packen (die `modDesc.xml` muss im
ZIP-Wurzelverzeichnis liegen) und in `…/My Games/FarmingSimulator2025/mods/` ablegen.

**Entwicklung:** Den Projektordner per Verzeichnis-Junction in den mods-Ordner verlinken:
```
mklink /J "…\mods\FS25_FlowLink" "…\FlowLink"
```
Spiel mit `-cheats` starten (Entwicklerkonsole `~`).

## Bedienung

1. Zu Fuß **O** drücken → FlowLink-Menü öffnet sich.
2. Reiter links wählen (Produktionen / Silos / Ställe / Einstellungen).
3. Links ein **Gebäude** wählen → rechts erscheinen dessen **Ausgänge** mit Modus/Ziel/Menge.
4. Ausgang markieren, unten:
   - **Modus wechseln** – Behalten → Verteilen → Verkaufen → Lagern
   - **Ziel wechseln** – automatisch (nächstes) ↔ ein festes Gebäude
   - **Menge/h wechseln** – Durchsatz begrenzen
5. **Einstellungen**-Reiter: Transportgebühr & Standard-Menge/h (native `< Wert >`-Umschalter).

Die Verteilung läuft automatisch jede Spielstunde. Verbindungen werden im Savegame
gespeichert (`<savegame>/FlowLink.xml`).

### Entwickler-Konsolenbefehle
| Befehl | Zweck |
|---|---|
| `flowLinkNodes` | eigene Gebäude mit Outputs/Inputs listen |
| `flowLinkMode <idx> <fillType> <hold\|distribute\|sell\|store>` | Modus setzen |
| `flowLinkPin <idx> <fillType> <zielIdx>` | Ziel pinnen |
| `flowLinkList` | konfigurierte Outputs anzeigen |
| `flowLinkTick` | sofort einen Verteil-Tick auslösen (mit Debug-Ausgabe) |
| `flowLinkStorages` | alle Ballen-/Palettenlager mit Index auflisten |
| `flowLinkInspectStorage <idx>` | Struktur eines gelagerten Objekts ausgeben (Debug) |
| `flowLinkInspectNode <idx>` | Spec-Flags/Produktions-Fill-Types/Stall-Paletten eines Gebäudes (Debug) |
| `flowLinkTargets <idx> <fillType>` | mögliche Ziele für ein Gut + freie Kapazität (Debug) |
| `flowLinkScan` | alle güter-relevanten Gebäude nach Spec kategorisiert (Debug) |
| `flowLinkDump` | ALLE eigenen Gebäude: komplette `spec_`-Liste + In/Outputs + Spec-Übersicht (Debug) |
| `flowLinkDump <Namensteil>` | dasselbe, gefiltert auf Gebäude mit dem Namensteil (auch fremde Farmen) |
| `flowLinkFind <Fill-Type-Text>` | wo steckt ein Gut? Zeigt Gebäude, die es HABEN/ANNEHMEN (Debug) |
| `flowLinkIgnoreName <Text>` | alle Gebäude mit dem Namensteil ausblenden (z.B. `Dorfbewohner`) |
| `flowLinkIgnore <idx>` / `flowLinkIgnored` / `flowLinkUnignore <Text\|all>` | einzeln ausblenden / auflisten / wieder einblenden |

---

## Roadmap / offene Punkte

- [x] ~~Misthaufen~~ eingebaut (Quelle & Ziel, Mist)
- [ ] **Fahrsilos** (`spec_bunkerSilo`) — technisch nur *lesend* möglich (Density-Map/Flächen-System,
      kein sauberer Liter-Zugriff); Integration als Quelle/Ziel bewusst ausgelassen
- [x] ~~**Paletten**-Lese-Logik (Object-Storage: Saatgut/Dünger/Ballen)~~ im Spiel bestätigt
- [x] ~~**Wolle/Eier** aus Ställen~~ eingebaut über `spec_husbandryPallets` (physischer Paletten-Spawner, nur Quelle)
- [x] ~~Verkaufen auch für Silos/Ställe~~ eingebaut (Nicht-Produktionen: Entnahme + Gutschrift
      zum Marktpreis via `economyManager:getPricePerLiter`; Produktionen weiterhin nativ)
- [ ] **Multiplayer**-Sync über eigene Events (aktuell server-autoritativ, MP ungetestet)
- [ ] Hilfe-Reiter im Menü, gaze-Shortcut (Gebäude anvisieren + Taste)
- [x] ~~Komprimierte DDS-Icons~~ neu erzeugt (DXT5) + eigene Motive; Generator: `tools/make_icons.py`
- [ ] Inline-`< Wert >`-Widgets pro Output-Zeile (statt unterer Buttons)

## Kompatibilität & Technik

- FS25 / GIANTS Engine 10, `descVersion="107"`.
- Globales Script (kein Placeable-Spec) — greift generisch auf `productionPoint`, `spec_silo`,
  `spec_husbandry*`, `spec_objectStorage` zu. Deshalb kompatibel mit Basisspiel- und Mod-Gebäuden.
- Server-autoritativ; Storages syncen über ihre eigenen Dirty-Flags.

## Credits & Referenzen

- Interaktions-Modell inspiriert von **Distribution Redux** (Bones).
- UI-Muster (eigenes TabbedMenu, native Settings-Widgets) orientiert an **Courseplay** und
  **FS25_TerraFarm** / **FS25_GarageMenu**.
- Base-Game-API-Referenz: `MyGameSteamOfficial/fs25-lua-api`.

## Lizenz

[MIT](LICENSE) © 2026 Jonas Laux.

---

*Entwickelt mit Unterstützung von Claude Code.*
