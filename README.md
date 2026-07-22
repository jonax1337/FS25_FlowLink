<div align="center">

# 🚜 FlowLink

### Automatische Hof-Logistik für den Landwirtschafts-Simulator 25

**Verkable deine Höfe.** Sag pro Gebäude einfach, *was mit den Gütern passieren soll* —
den Rest erledigt FlowLink. Kein Routen-Zeichnen, keine Anhänger-Fahrten, keine Handarbeit.

*Milch fließt zur Molkerei. Getreide zur Mühle. Gülle in die Biogasanlage. Ganz von allein.*

</div>

---

## ✨ Was FlowLink macht

Du öffnest ein sauberes Vollbild-Menü (**Taste `O`**), wählst ein Gebäude und stellst pro Ausgang
einen **Modus** ein. Ab dann verteilt FlowLink deine Güter **jede Spielstunde automatisch** — nach
**Bedarf und Nähe**.

| Modus | Was passiert |
|:--|:--|
| 🅷 **Behalten** | Nichts tun (Standard) |
| ➡️ **Verteilen** | An das nächste eigene Gebäude liefern, das die Ware braucht — oder an ein **festes Ziel** |
| 💰 **Verkaufen** | Direktverkauf bzw. zum Marktpreis |
| 📦 **Lagern** | Überschuss in deine Silos schieben |
| 🗑️ **Verwerfen** | Ersatzlos entfernen — perfekt für Abfälle ohne Marktwert (z.B. Schmutzwasser) |

**Highlights:**

- 🔗 **Kein Route-Zeichnen** — ein Klick pro Gebäude-Ausgang, fertig.
- 🧠 **Bedarfs- & nähebasiert** — liefert automatisch ans nächstgelegene Gebäude mit Bedarf.
- ⚙️ **Verarbeitungsketten laufen von selbst** — eingebundene Produktionen werden automatisch
  eingeschaltet und mit Wasser versorgt (z.B. **Wolle: waschen → trocknen → pressen → verkaufen**).
- 🎚️ **Durchsatz regeln** — Liter/Stunde pro Ausgang, plus optionale Transportgebühr.
- 🙈 **Aufräumen** — fremde/ungewollte Gebäude ausblenden; Umschalter „Aktive ↔ Ausgeblendete".
- 🔒 **Nur deine Gebäude** werden angezeigt und verlinkt.
- 💾 **Alles wird gespeichert** — deine Verbindungen bleiben im Savegame erhalten.

---

## 🏭 Unterstützte Gebäude & Güter

| Typ | Als Quelle | Als Ziel |
|:--|:--|:--|
| **Produktionen** (Basis **und** Mod) | alle Erzeugnisse | alle Zutaten |
| **Silos & Lager** | alle Fill-Types | alle Fill-Types |
| **Ställe** | Milch, Gülle, Mist, **Wolle & Eier** | Futter, **Stroh/Einstreu**, Wasser |
| **Ballen- & Palettenlager** | entlädt ganze Ballen/Paletten | — |
| **Misthaufen** | Mist | Mist |

> **Clever:** Wolle & Eier landen im Spiel als **freistehende Paletten** — FlowLink sammelt sie
> automatisch im Umkreis des Stalls/der Produktion ein. Kein manuelles Aufladen mehr.

---

## 🐑 Volle Unterstützung für **Hof Bergmann**

FlowLink wurde ausgiebig auf der beliebten **Hof-Bergmann-Map** getestet und unterstützt deren
eigenes Produktionssystem (`extendedProductionPoint`) vollständig:

- ✅ Alle Hof-Bergmann-Produktionen (Brutschrank, Butter, Käse, Backerei-Stufen, Kartoffeldämpfer …)
  werden als Quelle **und** Ziel erkannt.
- ✅ Die komplette **Schafwoll-Kette** läuft vollautomatisch: geschorene Wolle → Waschmaschine →
  Trockner → Ballenpresse → Verkauf.
- ✅ Gewächshäuser, Ställe, Misthaufen, Gülle-Handling — alles dabei.

Und weil FlowLink generisch auf die Spiel-Schnittstellen zugreift, funktioniert es genauso mit dem
**Basisspiel** und den meisten anderen **Map- & Gebäude-Mods** — ganz ohne Abhängigkeiten.

> 💡 **Tipp:** Hof Bergmann ordnet einige Dorf-Gebäude (z.B. die „Güllegrube (Dorfbewohner)")
> technisch deiner Farm zu. Willst du die nicht in der Liste haben, blende sie mit einem Befehl
> gesammelt aus: `flowLinkIgnoreName Dorfbewohner` (rückgängig mit `flowLinkUnignore Dorfbewohner`).

---

## 🎮 Bedienung

1. Zu Fuß **`O`** drücken → das FlowLink-Menü öffnet sich.
2. Oben den **Reiter** wählen: *Produktionen · Silos/Lager · Ställe · Einstellungen*.
3. Links ein **Gebäude** wählen → rechts erscheinen seine **Ausgänge**.
4. Einen Ausgang markieren und unten einstellen:
   - **Modus wechseln** — Behalten → Verteilen → Verkaufen → Lagern → Verwerfen
   - **Ziel wechseln** — automatisch (nächstes) ↔ ein festes Gebäude
   - **Menge/h wechseln** — den Durchsatz begrenzen
5. Fertig — die Verteilung läuft ab jetzt jede Spielstunde von selbst.

Im **Einstellungen**-Reiter stellst du Transportgebühr und Standard-Menge/h ein.

---

## 📦 Installation

1. Den Ordner als ZIP **`FS25_FlowLink.zip`** packen (die `modDesc.xml` muss im Wurzelverzeichnis
   des ZIPs liegen).
2. Die ZIP nach `…/My Games/FarmingSimulator2025/mods/` kopieren.
3. Im Spiel unter **Mods** aktivieren. Fertig.

---

## ✅ Kompatibilität

- **Farming Simulator 25** (GIANTS Engine 10).
- Kompatibel mit **Basisspiel-, Map- und Gebäude-Mods** — FlowLink verändert keine Gebäude und hat
  keine Abhängigkeiten.
- **Singleplayer:** vollständig getestet. **Multiplayer:** server-autoritativ, aber noch ungetestet.

---

## ❓ FAQ

**Verändert der Mod meine Gebäude?**
Nein. FlowLink liest und schreibt nur die vorhandenen Lager zur Laufzeit — keine platzierten Objekte,
keine Speicher-Manipulation an den Gebäuden selbst.

**Kostet der Transport etwas?**
Nur wenn du willst — die Transportgebühr pro Liter ist einstellbar (Standard: aus).

**Was ist mit Fahrsilos?**
Fahrsilos nutzen ein Flächen-/Density-Map-System, das sich nicht sauber beschreiben lässt — sie sind
bewusst **nicht** eingebunden.

---

## 🗺️ Ausblick

- Multiplayer-Synchronisation
- Ziel-Auswahl für **mehrere Ziele** direkt im Menü (Backend ist bereits fertig)
- Hilfe-Reiter im Menü

---

<details>
<summary>🛠️ <b>Für Profis: Konsolenbefehle</b> (Entwicklerkonsole <code>~</code>)</summary>

<br>

| Befehl | Zweck |
|:--|:--|
| `flowLinkNodes` | eigene Gebäude mit Aus-/Eingängen auflisten |
| `flowLinkList` | alle konfigurierten Ausgänge anzeigen |
| `flowLinkMode <idx> <fillType> <hold\|distribute\|sell\|store\|discard>` | Modus setzen |
| `flowLinkPin <idx> <fillType> <ziel1> [ziel2] …` | ein **oder mehrere** Ziele pinnen |
| `flowLinkSplit <idx> <fillType> <priority\|even>` | Aufteilung bei mehreren Zielen |
| `flowLinkTick` | sofort einen Verteil-Tick auslösen |
| `flowLinkIgnoreName <Text>` · `flowLinkIgnore <idx>` · `flowLinkIgnored` · `flowLinkUnignore <Text\|all>` | Gebäude aus-/einblenden |
| `flowLinkDebug` | zusätzliche Diagnose-Befehle an-/ausschalten |

**Mehrere Ziele** lassen sich aktuell so einstellen (Menü-Auswahl folgt):
`flowLinkPin 9 MILK 3 16` und `flowLinkSplit 9 MILK even` — Milch je zur Hälfte an zwei Betriebe.

</details>

## 🙏 Credits

- Interaktions-Idee inspiriert von **Distribution Redux** (Bones).
- UI-Muster orientiert an **Courseplay**.
- Getestet mit **Hof Bergmann**.

## 📄 Lizenz

[MIT](LICENSE) © 2026 Jonas Laux

<div align="center">

*Mit ❤️ und Claude Code entwickelt.*

</div>
