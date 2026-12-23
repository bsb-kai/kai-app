# KAI an Bord (iPhone)

App für das Handy eines Schiffs: Foto aufnehmen, Notiz dazu, senden. Das Foto liegt danach in KAI im Korb der Person, die zur
Aufnahmezeit an Bord angemeldet war. Keine Anmeldung am Handy, das Handy ist mit dem Schiff gekoppelt.

- **Koppeln:** in KAI einen Kopplungscode für das Schiff erzeugen (30 Minuten, einmal gültig), in der App Adresse
  (z. B. `https://kai.beispiel.de`) und Code eintragen. Der Schlüssel liegt im Schlüsselbund, nur auf diesem Gerät.
- **Ohne Netz:** jedes Foto wird zuerst auf dem Handy gesichert und von selbst nachgesendet: beim Öffnen, sobald Netz da ist und solange
  die App offen ist. Die Kennung (`ref`) bleibt gleich, KAI nimmt es nur einmal an, die Aufnahmezeit bleibt.
  Bei geschlossener App wird nicht gesendet.
- **Kopplung gelöst (401):** die App sagt es, wartende Fotos bleiben liegen und gehen nur an dasselbe Schiff.
- **Mediathek:** wird nie benutzt, die App fragt auch nicht danach.

## Schnittstelle

`POST /api/edge/bordhandy/koppeln` · `GET /api/edge/bordhandy/stand` · `POST /api/edge/bordhandy/foto` (Kopfzeile `X-Bordhandy`).

## Bauen

`brew install xcodegen && cd ios && xcodegen generate`, dann `KAIanBord.xcodeproj` öffnen. `KAI_ADRESSE` in `project.yml` füllt das
Adressfeld vor. Für ein echtes iPhone in Xcode unter „Signing & Capabilities“ das eigene Team wählen.

## Vorführung im Simulator

`python3 ios/werkzeuge/pruefserver.py` starten, App mit dem Argument `-vorfuehrung` öffnen, Adresse `https://kai.beispiel.de`, Code
`ABCD-2345`. Statt der Kamera gibt es gezeichnete Bilder, der Rest ist die echte App. `http://localhost:8765/steuer?netz=aus` nimmt das Netz weg.
