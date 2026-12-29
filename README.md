<h1 align="center">BlackPink Studio</h1>

<p align="center"><strong>Windows in Schwarz und Pink.</strong></p>

<p align="center">Portables Tool für Windows 11 x64. Gestalte Taskleiste, Fenster und unterstützte Apps in Schwarz und <strong>#FF0046</strong>. Wähle einzelne Anpassungen oder wende das BlackPink-Komplettprofil an.</p>

<p align="center">
  <a href="https://github.com/error8x69-ux/BlackPinkStudio/releases/latest/download/BlackPinkStudio.exe"><strong>Studio herunterladen</strong></a>
  · <a href="https://github.com/error8x69-ux/BlackPinkStudio/releases/latest/download/BlackPinkStudio-Portable.zip">Portables ZIP mit Profil</a>
  · <a href="https://github.com/error8x69-ux/BlackPinkStudio/releases/latest">Release-Details</a>
  · <a href="https://error8x69-ux.github.io/BlackPinkStudio/">Website</a>
</p>

<p align="center">
  <img src="https://error8x69-ux.github.io/BlackPinkStudio/assets/studio.png" width="840" alt="BlackPink Studio mit pinker Navigation und der Übersicht des Komplettprofils">
</p>

## Was du gestalten kannst

| Bereich | Anpassungen |
| --- | --- |
| **Windows** | Schwarze Titelleisten, pinke Fensterränder und Akzente in Start, Explorer, Einstellungen, Task-Manager und Kontextmenüs. |
| **Taskleiste** | Rechte Taskleiste mit Auto-Hide und pinken Symbolen. Dazu kommen Infobereich, Benachrichtigungen, moderne Einblendungen und der klassische Lautstärkemixer. |
| **Apps** | JDownloader mit automatischer BlackEye-Installation, pinken Balken und Prozentzahlen, sichtbarer Auswahl, pinken Plus-/Minus-Symbolen und dezenten Spaltentrennern. Dazu gibt es App-Symbole, etwa für MPC-HC. |
| **Weitere Optionen** | Neu gezeichnete Symbole, eigenes Hintergrundbild, dunkle Windows-Farben, klassische Explorer-Optionen, Mauszeiger, Lautstärkesteuerung per Mausrad und optionaler Suchausschluss. |

## Nach einer Windows-Neuinstallation

1. **Studio öffnen.** Starte die portable EXE unter Windows 11 x64.
2. **Auswahl prüfen.** Wähle das BlackPink-Komplettprofil oder aktiviere einzelne Optionen. Studio zeigt an, welche Anpassungen verfügbar sind.
3. **Anwenden.** Studio legt eine Sicherung an. Über **Sicherungen** kannst du Änderungen zurücknehmen. Melde dich anschließend neu an, damit der Fensterrand-Helfer startet.

## Hinweise zur Einrichtung

- Studio bezieht fehlende Voraussetzungen aus den offiziellen Releases und prüft die hinterlegten Hashes. Die [Prüfsummen für Studio](https://github.com/error8x69-ux/BlackPinkStudio/releases/latest/download/SHA256.txt) stehen im aktuellen Release.
- Schließe JDownloader vor dem Anwenden. Falls BlackEye fehlt, nutzt Studio den JDownloader-Updater. Dafür braucht der erste Lauf Internetzugang. Die Fortschrittsoption funktioniert auch einzeln und benötigt Java 11 oder neuer. Studio generiert die Änderungen lokal aus kompatiblen, unsignierten JARs.
- Die Fensterränder erscheinen an normalen aktiven und inaktiven Fenstern. Beim Neustart der Windows-Oberfläche setzt der Helfer die Farben zurück. Apps mit eigener Titelleiste zeichnen diese weiterhin selbst.
- Das Windows-Design verwendet den installierten Aero-Stil als Basis. Die Optik weicht an einigen Stellen vom privaten Referenz-Theme und Iconpack ab.
- Wähle den Ordner für den Suchausschluss unter **Profile**. Konten, Taskleisten-Anheftungen und Monitoreinstellungen sind rechnergebunden. Zum Anheften kannst du die von Studio angelegten Verknüpfungen verwenden.

Windows- und App-Updates können die Kompatibilität verändern. Eine neuere JDownloader-Version kann aktualisierte Patch-Eingaben erfordern.

## Build und Tests

Der Build benötigt ein JDK ab Version 11. In Windows PowerShell aus dem Repository ausführen:

~~~powershell
.\build\Build.ps1
.\tests\Run-Tests.ps1
~~~

Die EXE liegt im Ordner dist. Tests für die JDownloader-Fortschrittsanpassung akzeptieren mit -JDownloaderFixtures einen lokalen Ordner mit kompatiblen Originaldateien Core.jar und syntheticaBlackEye.jar. Der öffentliche Build wurde in einer frisch eingerichteten Windows-11-Enterprise-VM (26H2, Build 26300) getestet. Der erste Lauf hat den fehlenden Windhawk-Compiler aufgedeckt. Im korrigierten Lauf wurden alle 25 auf dem Basissystem angebotenen Komplettprofil-Komponenten angewendet. MPC-HC, JDownloader und ein Suchausschluss wurden zusätzlich geprüft.

Die [Drittanbieterhinweise](THIRD-PARTY-NOTICES.md) benennen Quellen und Lizenzen der eingebundenen Komponenten.
