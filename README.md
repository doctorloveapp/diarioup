# DiarioUp

DiarioUp è un'app Flutter indipendente per organizzare compiti, orario e
comunicazioni scolastiche di DidUP Famiglia. La consultazione passa da un
database cifrato sul dispositivo, così compiti e allegati già sincronizzati
restano disponibili offline.

| Voce | Dettaglio |
| --- | --- |
| Release | **11.9.4+24** |
| Piattaforma di rilascio | Android 9+ |
| Toolchain | Flutter 3.38.5 in CI, Dart 3.10+ |
| Persistenza | Drift, SQLite cifrato e FTS5 |
| Distribuzione | [Release Android firmate](https://github.com/doctorloveapp/diarioup/releases) |
| Documentazione | [Manuale utente](manuale.md) · [Piano di progetto](piano_diarioup_fasi.md) · [Regole di sviluppo](AGENTS.md) |

## Indice

- [Installazione e aggiornamenti](#installazione-e-aggiornamenti)
- [Diario, orario e condivisione](#diario-orario-e-condivisione)
- [Circolari e allegati](#circolari-e-allegati)
- [Architettura](#architettura)
- [Dati e sicurezza](#dati-e-sicurezza)
- [Sviluppo, CI e release](#sviluppo-ci-e-release)
- [Monitoraggio DidUP](#monitoraggio-didup)
- [Supporto](#supporto)

## Installazione e aggiornamenti

1. Scarica l'APK firmato dalla [release GitHub](https://github.com/doctorloveapp/diarioup/releases).
2. Aprilo sul dispositivo. Se Android lo richiede, autorizza l'installazione
   per l'app con cui hai aperto il file.
3. Per aggiornare, installa sopra la versione esistente. Android richiede lo
   stesso certificato e un codice di versione compatibile.
4. Al primo avvio, accedi a DidUP Famiglia e seleziona il profilo.

L'installazione normale usa il selettore Android. Per il collaudo con Debug USB
e Android Platform Tools, usa il comando seguente dalla radice del progetto.

```powershell
adb install -r dist/DiarioUp-production-release-sideload.apk
```

Il controllo degli aggiornamenti consulta le release pubbliche in background.
Puoi disattivarlo da **Impostazioni**. Quando trova una nuova versione, DiarioUp
mostra il link alla release.

## Diario, orario e condivisione

- **Diario e Materie.** Consulta i compiti per data o per materia e gestisci
  checklist, note personali e promemoria locali.
- **Orario.** Associa materia e colore a ciascuna lezione. Le assegnazioni
  seguono l'alunno e l'anno scolastico. Se c'è un orario precedente compatibile
  sul dispositivo, **Recupera materie precedenti** completa le celle vuote.
- **Condivisione.** Esporta in PDF la settimana corrente, la prossima, tutte le
  settimane future, un giorno o le materie selezionate. **Settimane future**
  include le scadenze da oggi in poi, anche per i compiti completati. Per
  materia l'esportazione copre tutte le
  settimane, compresi i compiti completati. Il PDF esclude le note personali
  e riporta classe e sezione quando disponibili.
- **Impostazioni.** Personalizza l'app, gestisci il profilo e accedi a
  **Info & Privacy** per esportare i compiti, consultare la diagnostica o
  cancellare i dati locali.

## Circolari e allegati

La scheda **Circolari** unisce Bacheca e Bacheca alunno del profilo attivo.
La categoria originale fornita da Argo e gli argomenti ricavati localmente
sono distinti. **Recenti** azzera i filtri. **Letta** e **Salvata** valgono
sul dispositivo. L'eventuale presa visione o adesione ufficiale si effettua
sul portale Argo.

### Formati

| Formato | Consultazione e indicizzazione |
| --- | --- |
| PDF | Anteprima per pagina, zoom e OCR locale per le scansioni |
| XLSX | Fogli, celle, valori delle formule già calcolati e zoom a due dita |
| DOCX, ODT | Lettura di testo e tabelle con zoom a due dita |
| TXT, CSV | Anteprima del testo e ricerca. CSV visualizzato come testo |
| JPEG, PNG | Anteprima ingrandibile e testo riconosciuto con OCR locale |
| ZIP | Elenco dei file e anteprima testuale dei documenti supportati al primo livello di archiviazione |
| Altri formati | Download dell'originale e **Salva una copia** |

La ricerca locale FTS5 ignora maiuscole e accenti e apre il risultato nella
pagina, nel foglio o nella sezione pertinente. Le anteprime Office sono in
sola lettura e privilegiano il contenuto. **Salva una copia** permette di
aprire l'originale con un'app dedicata se servono impaginazione, grafici,
immagini incorporate o funzioni di modifica.

Il download ha un limite di 20 MiB per file e l'archivio locale degli originali
è limitato a 250 MiB. Il lettore limita la decompressione a 8 MiB per singola
voce e 24 MiB complessivi per archivio, fino a 100 file visibili in uno ZIP.
Gli archivi annidati o protetti richiedono l'originale. Le formule e i
collegamenti esterni nei documenti non vengono eseguiti. Argo accetta
estensioni arbitrarie e documenta anche l'uso di ODT e ZIP. [Guida Bacheca Argo](https://www.argosoft.it/argox/docx/guidesintetiche/scuolanext/Guida_alle_bacheche_2.0.pdf) · [Manuale Argo dirigente](https://www.argosoft.it/argox/docx/didup/manuale_dirigente.pdf#page=36)

### Calendario e spazio sul dispositivo

**Calendario** raccoglie le date operative. I promemoria usano il fuso
Europe/Rome. Le date ambigue o ricavate da OCR restano in **Date da verificare**,
dove puoi impostare una data certa oppure rimuovere l'allegato con la circolare.

Una circolare entra in **Scaduti** quando ha almeno una data operativa certa
e tutte le sue date certe sono passate. Puoi rimuovere una o più circolari e
gli allegati locali dopo conferma. DiarioUp registra la revisione rimossa per
evitare di riscaricare lo stesso contenuto. La modifica riguarda il dispositivo.

## Architettura

```text
Presentation → Domain ← Data
```

| Percorso | Responsabilità |
| --- | --- |
| `lib/src/domain` | Entità, regole di business e contratti |
| `lib/src/data` | Dio, autenticazione, repository, parser e Drift |
| `lib/src/presentation` | Schermate, routing, provider Riverpod e design system |
| `android/app/src/main` | Rendering PDF, OCR locale, selettore documenti e integrazioni Android |
| `drift_schemas`, `test` | Snapshot delle migrazioni e verifiche automatiche |
| `scripts`, `.github/workflows` | Sentinella, test operativi e CI |

Il client usa OAuth/PKCE e l'API DidUP Famiglia Web. Compiti e circolari hanno
sincronizzazioni separate. I download degli allegati usano URL temporanei
su HTTPS, privi di bearer e cookie. Il contenuto rimane consultabile quando
un aggiornamento remoto è indisponibile.

## Dati e sicurezza

- La password è inviata a DidUP durante l'accesso e non viene memorizzata. I
  token di sessione e la chiave del database usano il secure storage.
- Originali, testo indicizzato, note e impostazioni risiedono sul dispositivo.
  OCR e lettori Office lavorano localmente. Il rendering PDF usa file
  temporanei privati. Una copia esterna viene creata solo su richiesta.
- Le conferme scolastiche ufficiali restano sul portale. Le notifiche
  locali delle circolari usano un canale separato dai compiti e richiedono il
  permesso del sistema.
- Keystore e configurazioni di firma vengono forniti dall'ambiente locale
  o dal secret store. I log diagnostici escludono segreti e dati scolastici.

[Informativa privacy](assets/privacy/informativa_privacy.txt) · [Licenze dei componenti delle circolari](assets/licenses/circulars.txt)

## Sviluppo, CI e release

### Verifiche locali

```powershell
flutter pub get
dart format lib test
flutter analyze
flutter test
python -m unittest scripts.test_monitor_didup
```

Per eseguire accessi reali, configura `DIDUP_OAUTH_CLIENT_ID`,
`DIDUP_REDIRECT_URI` e `DIDUP_CLIENT_VERSION` tramite Dart define locali o CI.
I test usano dati sintetici e non richiedono credenziali scolastiche. In caso
di modifiche allo schema Drift, aggiorna gli snapshot e riesegui i test di
migrazione.

```powershell
dart run build_runner build
dart run drift_dev make-migrations
```

Il job **quality** esegue analisi e test. La build APK di debug si può avviare
manualmente o da un branch `release/**`. Il job iOS senza firma è manuale. Le
anteprime native PDF e l'OCR degli allegati sono implementati per Android. [Workflow CI](.github/workflows/ci.yml)

### APK firmato

Configura i parametri DidUP e il keystore con le variabili d'ambiente descritte
nella guida di firma. Esegui lo script dalla radice del progetto. [Guida alla firma Android](android/signing/README.md)

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tool\build_sideload_release.ps1 -Environment production
```

Lo script genera `dist/DiarioUp-production-release-sideload.apk` e verifica
risorse e firma del pacchetto. Per il collaudo usa un aggiornamento sopra la
versione precedente e controlla migrazione, accesso, ricerca offline,
notifiche e apertura degli allegati. [Procedura di collaudo Android](docs/manuale_test_dispositivo.md)

## Monitoraggio DidUP

La sentinella controlla periodicamente App Store, commit e issue upstream.
Il workflow invia gli avvisi critici o alti usando i secret SMTP. La baseline
versionata avanza dopo la revisione dei cambiamenti, così gli avvisi ancora
da esaminare restano visibili. Il comando seguente esegue il controllo locale
senza inviare email.

```powershell
python scripts/monitor_didup.py --fail-on-alert
```

[Workflow Watchdog](.github/workflows/monitor.yml) · [Baseline di compatibilità](scripts/baseline.json)

## Supporto

Per segnalare un problema indica versione dell'app, modello del dispositivo,
versione Android, passaggi per riprodurlo e codice diagnostico, se disponibile.
Oscura nomi, codici scuola e contenuti scolastici dagli screenshot. Password,
token e cookie devono restare privati. [Apri una issue](https://github.com/doctorloveapp/diarioup/issues/new)
