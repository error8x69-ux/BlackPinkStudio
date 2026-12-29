# BlackPink Studio

Portables Tool für Windows 11 x64. Es richtet Windows und unterstützte Programme in Schwarz und **RGB 255, 0, 70** ein. Jede Karte lässt sich einzeln wählen und über die Sicherungen zurücknehmen.

[Website und Download](https://error8x69-ux.github.io/BlackPinkStudio/)

## Nach einer Windows-Neuinstallation

1. **BlackPinkStudio.exe** aus den [Releases](https://github.com/error8x69-ux/BlackPinkStudio/releases) herunterladen und starten.
2. **BlackPink-Komplettprofil** wählen. Es enthält die verfügbaren Anpassungen des gespeicherten Setups einschließlich rechter Taskleiste, Auto-Hide, pinker Fensterränder und schwarzer Titelleisten.
3. Auswahl prüfen und **Anwenden** klicken. Fehlende Voraussetzungen lädt Studio bei Bedarf aus den offiziellen Releases und prüft ihre hinterlegten Hashes. Neu anmelden, damit der Fensterrand-Helfer startet.

App-Anpassungen setzen die jeweilige App voraus. JDownloader für die Anpassung normal schließen. Den persönlichen Ordner für den Windows-Suchausschluss unter **Profile** auswählen. Konten, Taskleisten-Anheftungen und Monitoreinstellungen sind rechnergebunden. Programme lassen sich über die von Studio angelegten Verknüpfungen selbst anheften.

## Was das Paket einrichtet

- Pinke Fensterränder und schwarze Standard-Titelleisten für aktive und inaktive Fenster. Maximierte und bildschirmfüllende Fenster erhalten keinen pinken Rand. Der Helfer setzt die Farben zurück, wenn er einen Neustart der Windows-Oberfläche erkennt.
- Explorer, Einstellungen, Start, Task-Manager, Kontextmenüs, Taskleiste, Infobereich, Benachrichtigungen, klassischen Lautstärkemixer und moderne Einblendungen.
- Neu gezeichnete Symbole, ein eigenes Hintergrundbild, dunkle Windows-Farben und ein Windows-Design auf Basis des installierten Aero-Stils. Die Optik weicht an einigen Stellen vom privaten Referenz-Theme und Iconpack ab.
- JDownloader mit sichtbarer Auswahl, pinken Plus-/Minus-Symbolen, Fortschrittsbalken, Prozentzahlen und dezenten Spaltentrennern. Studio generiert die geänderten Klassen lokal aus kompatiblen, unsignierten JARs. Die Fortschrittsoption verwendet Java 11 oder neuer.
- App-Symbole, klassische Explorer-Optionen, Mauszeiger, Lautstärkesteuerung per Mausrad und optionalen Suchausschluss.

Bei Bedarf lädt Studio BlackEye über den JDownloader-Updater nach. Dafür braucht der erste Lauf Internetzugang. Die Fortschrittsoption aktiviert BlackEye auch einzeln. Beim nächsten Start von JDownloader sind die Balken und Prozentzahlen pink.

Windows- und App-Updates können die Kompatibilität verändern. Studio zeigt verfügbare Karten in der Prüfung an. Ein Wechsel zu einer neueren JDownloader-Version kann aktualisierte Patch-Eingaben erfordern. Apps mit eigener Titelleiste zeichnen diese weiterhin selbst.

## Build und Tests

Der Build benötigt ein JDK ab Version 11. In Windows PowerShell aus dem Repository ausführen:

~~~powershell
.\build\Build.ps1
.\tests\Run-Tests.ps1
~~~

Die EXE liegt im Ordner dist. Tests für die JDownloader-Fortschrittsanpassung akzeptieren mit -JDownloaderFixtures einen lokalen Ordner mit kompatiblen Originaldateien Core.jar und syntheticaBlackEye.jar. Der öffentliche Build wurde in einer frisch eingerichteten Windows-11-Enterprise-VM (26H2, Build 26300) getestet. Der erste Lauf hat den fehlenden Windhawk-Compiler aufgedeckt. Im korrigierten Lauf wurden alle 25 auf dem Basissystem angebotenen Komplettprofil-Komponenten angewendet. MPC-HC, JDownloader und ein Suchausschluss wurden zusätzlich geprüft.

Die [Drittanbieterhinweise](THIRD-PARTY-NOTICES.md) benennen Quellen und Lizenzen der eingebundenen Komponenten.
