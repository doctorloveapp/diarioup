# DiarioUp

DiarioUp è un'agenda Flutter indipendente che organizza i compiti DidUP in un
database locale cifrato. La UI legge esclusivamente dal database locale e resta
utilizzabile offline. Password, contenuti scolastici e log tecnici non vengono
inviati a servizi di analisi.

Versione corrente: **1.9.2+22**.

La release usa l'API Famiglia Web su `didattica.portaleargo.it/famiglia/api/`,
con versione protocollo **4.1.0** e `os-type: WEB`. Sostituisce gli endpoint
mobile `appfamiglia/api/rest`, che restituiscono HTTP 503 dopo l'autenticazione.
Il flusso OAuth/PKCE rimane invariato. Nell'APK **1.8.1+19** il parametro di build
`DIDUP_CLIENT_VERSION` contiene **1.30.3** come metadato dell'adattatore; gli
header delle API Famiglia usano invece **4.1.0**. Entrambi sono validati come
versioni numeriche.

Le sessioni precedenti vengono convertite al primo accesso alla rete, conservando
il profilo selezionato. Il rinnovo usa il grant OAuth `refresh_token`, seguito
dal recupero dei token applicativi Web e di tutti i profili autorizzati.
Se il server revoca il refresh token, occorre effettuare nuovamente il login;
la password non viene memorizzata. Un errore temporaneo durante il recupero dei
profili conserva il token appena rinnovato. Database cifrato, checklist, note,
personalizzazioni e formato dei PDF restano invariati.

Il login SSO gestisce cookie temporanei per host/dominio e fino a quindici
passaggi, incluse le pagine HTML di consenso e i redirect relativi del portale.
Le pagine vengono interpretate senza eseguire JavaScript; il consenso resta
limitato al portale autorizzato e agli scope già richiesti.

Il client attende fino a 60 secondi per la risposta DidUP. Le sole letture di
compiti e profilo vengono ritentate al massimo due volte, con attese di 1 e 2
secondi, in caso di timeout, connessione interrotta o HTTP 502/503/504. Credenziali,
codici OAuth e rinnovo dei token non vengono reinviati automaticamente. Un timeout
non è indicato come credenziali errate e non cancella la sessione salvata.

## Installazione dell'APK

Il dispositivo deve usare Android 9 o successivo.

**Installazione**

1. Scarica il file **DiarioUpVer(x.x.x).apk** allegato nell'ultima release disponibile.
2. Trasferisci il file sul tuo dispositivo Android (versione minima richiesta: Android 9).

3. **Attiva le Opzioni sviluppatore** (necessarie su alcuni dispositivi):
   - Apri le **Impostazioni**.
   - Vai su **Informazioni sul telefono** (o **Informazioni sul dispositivo** / **Info sul software**).
   - Scorri fino a **Numero build** (o **Versione MIUI** / **Numero build** a seconda del produttore).
   - Tocca **7 volte** di seguito il **Numero build**.
   - Apparirà un messaggio che conferma l’attivazione delle **Opzioni sviluppatore**.
   - Torna indietro nelle Impostazioni: ora troverai la voce **Opzioni sviluppatore** (di solito in fondo o nella sezione Sistema).

4. **Autorizza l’installazione da fonti sconosciute**:
   - Vai su **Impostazioni → App → Accesso speciale → Installa app sconosciute**  
     *(oppure cerca “Installa app sconosciute”)*.
   - Seleziona l’app con cui aprirai l’APK (es. **File**, **Download**, **Chrome**, **Gestore file**).
   - Attiva **Consenti da questa fonte**.

5. Apri il file APK scaricato e procedi con l’installazione.
6. Al primo avvio inserisci le tue credenziali DidUP.

**Sicurezza**  
L’app è stata testata per garantire la sicurezza dei dati: le tue credenziali restano esclusivamente sul tuo dispositivo.

In alternativa, con Android Platform Tools e Debug USB abilitato:

```text
adb install -r dist/DiarioUp-production-release-sideload.apk
```

DiarioUp non contiene una modalità demo: ogni accesso viene verificato dal
servizio DidUP. Una nuova installazione parte con il diario vuoto. Dopo il primo
accesso, la sessione viene ripristinata dal Secure Storage: la password non viene
salvata e non deve essere reinserita a ogni apertura.

## Uso e condivisione

Dopo onboarding e accesso, la scheda **Diario** mostra i compiti per scadenza;
**Materie** li raggruppa per materia, **Orario** mostra la settimana scolastica
e **Impostazioni** gestisce foto profilo, sfondo del diario, colori dell'app,
promemoria, aggiornamenti, privacy ed esportazione dati.

Nella scheda **Orario**, toccare una lezione per associarle la materia e un
colore. Il selettore in alto alterna i nomi dei professori e delle materie; le
modifiche restano disponibili offline nel database cifrato. Il pulsante **X**
torna rapidamente al Diario.

Il controllo aggiornamenti è attivo per impostazione predefinita e consulta in
background soltanto la release pubblica più recente su GitHub. Se esiste una
versione successiva, DiarioUp propone il link ufficiale senza bloccare l'avvio.
Il controllo può essere disattivato in **Impostazioni**.

Per condividere i compiti, toccare l'icona **Condividi** nella Dashboard,
scegliere **Settimana corrente**, **Settimana prossima**, giorno o materia e
confermare **Crea e condividi PDF**. La settimana prossima comprende le
scadenze dal prossimo lunedì alla domenica successiva.
Con **Materia specifica** si possono scegliere più materie, anche con
**Seleziona tutte** / **Deseleziona tutte**. Il PDF le raggruppa in sezioni,
con nome della materia ripetuto sulle pagine successive e compiti in ordine di
scadenza dentro ciascuna sezione. Non ci sono limiti di data: sono inclusi
compiti passati, presenti, futuri e senza scadenza, inclusi quelli completati.
Titolo e nome file indicano esplicitamente l'intero storico di tutte le settimane;
il titolo include la data di creazione. Ogni PDF riporta classe e sezione del
profilo interessato, recuperate da Argo e conservate nel secure storage per
la condivisione offline. Se assenti, compare «Classe non disponibile».
Settimana e Giorno mantengono l'ordine cronologico e includono anche i completati.
Le note personali restano sempre escluse. Il PDF
mostra il giorno della settimana accanto a ogni scadenza e usa un nome file
descrittivo basato sulla selezione. Viene creato nell'area temporanea dell'app e
cancellato quando il foglio di condivisione si chiude.

## Segnalazione bug

## Circolari (1.9.0)

La nuova scheda **Circolari**, accanto a Diario e Materie, archivia Bacheca e
Bacheca alunno del profilo attivo. Lo storico viene richiesto separatamente dai
compiti: la sincronizzazione dei due archivi resta indipendente. La fonte non
espone una distinzione certa tra circolari e altri messaggi, quindi vengono
mostrate tutte le comunicazioni restituite per il profilo. La categoria originale
rimane distinta dagli argomenti assegnati localmente. Il numero viene mostrato
solo se esplicitamente riconoscibile nel testo come «Circolare n. …».

Gli allegati PDF e XLSX vengono scaricati e indicizzati automaticamente. Per
gli XLSX, **Apri allegato** permette di scegliere un foglio e leggere le celle
anche offline. **Letta** e **Salvata** sono stati locali: nessuna azione della
funzione invia presa visione, adesione o altra conferma ufficiale ad Argo.
Ricerca, filtri, argomenti, calendario e apertura degli allegati scaricati funzionano
offline. La ricerca FTS5 ignora maiuscole e accenti, dà più peso al titolo rispetto
al testo degli allegati e indica la pagina PDF o il foglio XLSX pertinente.
Passando da **Argomento** a **Recenti**, i filtri vengono azzerati.

Da **Scaduti** puoi rimuovere una o più circolari e i relativi allegati dal telefono.
Compaiono solo le circolari con almeno una data operativa certa e tutte le date
certe passate, secondo il calendario di Roma. DiarioUp conserva un riferimento
locale per profilo e revisione. Scarica di nuovo la circolare se riceve una
rettifica o un aggiornamento degli allegati. L'azione riguarda solo
l'archivio locale e i PDF temporanei dell'app.

Le date operative vengono ricavate da testo e allegati con regole locali,
conservando il passaggio originale. Date prive di anno certo, contraddittorie,
destinate esplicitamente ad altra classe o riconosciute via OCR rimangono **Da
verificare**, senza notifiche automatiche. Sono riconosciuti numeri di data con
anno completo e mesi italiani; i periodi di chiusura richiedono estremi espliciti.
L'estrazione è conservativa: il documento originale resta sempre la fonte da
consultare, soprattutto per impaginazioni complesse e date descritte indirettamente.

In **Calendario → Date da verificare**, scegli **Imposta data certa** per
inserire la data operativa verificata sul documento oppure **Elimina dal
telefono** per rimuovere la circolare e gli allegati locali. La data inserita
vale per il profilo e la revisione correnti e segue le impostazioni delle
notifiche delle circolari.

Nel pannello notifiche della sezione si trova un solo interruttore (inizialmente
OFF) e un solo anticipo 0–30 giorni per tutte le date certe del profilo. Gli avvisi
usano il fuso Europe/Rome e un canale separato dai compiti. Non contengono nomi
degli studenti e aprono la circolare soltanto se il profilo è accessibile.
Le notifiche locali sono conservate dal sistema e ripristinate al riavvio tramite
il ricevitore già presente; arresto forzato e restrizioni energetiche possono
impedirne la consegna. L'app non esegue un servizio permanente di download quando
è chiusa. La coda riprova errori di rete mentre l'app è in esecuzione e al ritorno
in primo piano. Vengono pianificati fino a 256 avvisi futuri, ricalcolati alle
successive aperture e sincronizzazioni.

Metadati, allegati originali (BLOB), testo di pagine e fogli, stati e FTS5 sono conservati
nello stesso database cifrato, migrato dalla versione 4 alla 5. Non viene creata
una cartella di PDF persistenti in chiaro. Il rendering Android usa un file
temporaneo nell'area privata, cancellato al termine; eventuali residui da un
arresto improvviso vengono rimossi all'avvio. **Salva una copia** esporta soltanto
su richiesta attraverso il selettore di sistema. Limiti: 20 MiB per documento,
120 pagine, 3 milioni di caratteri estratti per PDF, archivio originali 250 MiB.
Gli XLSX vengono letti sul dispositivo in sola lettura. Vengono mostrati
i valori salvati nel file, compresi i risultati delle formule già calcolate.
L'app non esegue formule e non apre collegamenti esterni. Gli altri formati
vengono segnalati come non supportati.

L'orario conserva materie e colori per l'alunno e per l'anno scolastico anche
quando Argo restituisce una nuova scheda. Se un orario precedente compatibile
è ancora sul telefono, in **Orario** appare **Recupera materie precedenti**.
Il recupero su conferma completa le celle vuote. La migrazione 6 → 7 aggiunge
il riferimento all'identità dell'alunno conservando i dati esistenti.

Integrazione verificata sul codice di
[`DanielVd/portaleargo-api`, commit 78e5c71](https://github.com/DanielVd/portaleargo-api/tree/78e5c71423685cec1469bc3c8ed0d9d8d3e8ac0f):
`famiglia/storicobacheca`, `famiglia/storicobachecaalunno` e i relativi
`downloadallegatobacheca` / `downloadallegatobachecaalunno`. I link temporanei sono
risolti al momento e non persistiti; i download non portano bearer o cookie,
accettano soltanto HTTPS e host Argo verificati e bloccano redirect esterni.
Non sono documentati parametri di paginazione, una durata garantita dei link o
checksum dei file: non vengono inventati. Assenze e risposte parziali non
cancellano il materiale locale. Una sostituzione di file senza alcun segnale di
modifica nei metadati remoti non è rilevabile con certezza.

L'elaborazione nativa dei PDF è implementata per **Android**; iOS non è ancora
collaudato per questa funzione. Dipendenze native: PDFBox-Android 2.0.27.0 e
Tesseract4Android 4.9.0 (Apache-2.0), modello italiano `tessdata_fast` incluso
offline. Licenze e provenienza sono in `assets/licenses/circulars.txt`; il modello
è vincolato a commit e SHA-256. Nessun servizio OCR cloud o IA remota. Il
generatore dei PDF condivisi dei compiti mantiene lo stile precedente.

## Segnalazione bug

Aprire una segnalazione nelle
[GitHub Issues](https://github.com/doctorloveapp/diarioup/issues) indicando:

- versione DiarioUp visibile in **Impostazioni → Info & Privacy**;
- modello del dispositivo e versione Android/iOS;
- passaggi essenziali per riprodurre il problema;
- ultimo errore mostrato nel **Log di diagnostica**, se presente.

Non pubblicare password, cookie, token, codici scuola, nomi di studenti o testi
dei compiti. Prima di allegare uno screenshot, oscurare ogni dato personale.

## Sviluppo e verifiche

Il Watchdog esclude esclusivamente gli aggiornamenti dell'issue
`Rocciadura/didupAPI-wrapper#3`, affrontata nelle release `1.6.0+13` e `1.6.1+14`.
L'esclusione è dichiarata in `IGNORED_ISSUES` in `scripts/monitor_didup.py`:
le altre issue, anche quelle con numero 3 in repository diversi, i cambiamenti
ai file e le nuove versioni DidUP restano monitorati. Per riprendere gli avvisi
di quell'issue, rimuovere la sua coppia repository/numero dall'elenco.

Dal 21 novembre 2026 è monitorato anche il fork
[`DanielVd/portaleargo-api`](https://github.com/DanielVd/portaleargo-api),
che documenta la migrazione Famiglia Web nel
[commit 6a85c02](https://github.com/DanielVd/portaleargo-api/commit/6a85c02e298239a81d3a1d0435ec72fb3e83833e).
La baseline del fork è `78e5c71423685cec1469bc3c8ed0d9d8d3e8ac0f`.
Le issue HTTP 503 degli altri repository restano monitorate: non vengono
ignorate automaticamente dopo questa migrazione. Per attivare su GitHub le
modifiche alla sentinella, pubblicare anche script e baseline aggiornati.

Verifica del **25 novembre 2026**: la versione ufficiale DidUP **1.30.4**
([App Store](https://itunes.apple.com/lookup?bundleId=it.argosoft.didup.famiglia.new))
riporta correzioni per PFI e conteggio delle prenotazioni dei ricevimenti.
Le teste dei quattro repository monitorati sono invariate; le issue
[`DTrombett/portaleargo-api#303`](https://github.com/DTrombett/portaleargo-api/issues/303)
e [`Rocciadura/didupAPI-wrapper#6`](https://github.com/Rocciadura/didupAPI-wrapper/issues/6)
sono gli stessi avvisi sugli endpoint mobile già sostituiti in DiarioUp.
Da questi segnali non emerge una modifica necessaria al protocollo Web:
si mantiene l'APK **1.8.1+19**, senza generare la **1.8.2+20**.

La baseline ora riconosce DidUP **1.30.4** e gli aggiornamenti delle issue già
esaminati fino al controllo del 25 novembre. Le issue **#303** e **#6** non sono
escluse: nuovi aggiornamenti, commit e versioni ufficiali continuano a generare
avvisi. Lo script scarta anche eventuali risultati API con data già esaminata;
date mancanti o illeggibili restano segnalabili. Il limite temporale della nuova
baseline viene acquisito prima delle richieste, così un aggiornamento durante
il controllo resta rilevabile nel controllo successivo. La baseline viene
salvata solo con `--update-baseline`, dopo la revisione; il workflow non avanza
automaticamente gli avvisi ancora da esaminare.

Il progetto segue `Presentation → Domain ← Data`; Drift cifrato è la single
source of truth. Per la verifica locale:

```text
flutter pub get
flutter analyze
flutter test
```

L'esecuzione dell'app richiede i Dart define `DIDUP_OAUTH_CLIENT_ID`,
`DIDUP_REDIRECT_URI` e `DIDUP_CLIENT_VERSION`, forniti tramite configurazione
locale o CI e mai incorporati nel repository.

Per creare un APK release firmato, impostare i segreti descritti in
`android/signing/README.md` e avviare:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tool\build_sideload_release.ps1 -Environment production
```

La procedura estesa di collaudo è in `docs/manuale_test_dispositivo.md`. Le
verifiche legali e live indicate nel piano restano gate necessari prima di una
distribuzione pubblica.
