# DiarioUp — Manuale di test su dispositivo Android

## Circolari — collaudo 1.9.0+20

Installare con `adb install -r dist/DiarioUp-1.9.0+20-release.apk`: non
disinstallare e non usare `pm clear`. Verificare che il diario, le note e gli
stati di completamento già presenti siano conservati.

1. Aprire **Circolari**. Attendere la sincronizzazione dei due storici. Controllare
   messaggi senza allegati, con uno e con più PDF. Non toccare alcun comando di
   presa visione sul portale: in DiarioUp lettura e salvataggio sono solo locali.
2. Senza aprire le singole schede, attendere il completamento automatico della
   coda. Controllare stato di download e numero di allegati ricercabili. Cercare
   una parola presente soltanto in un PDF: il risultato deve indicare file e pagina.
3. Cercare una parola presente anche in un titolo: la corrispondenza nel titolo
   deve precedere quella nel solo allegato. Provare accenti, più parole e segni
   di punteggiatura; verificare una sola scheda per comunicazione.
4. Controllare **Da leggere**, **Salvate**, **Categoria**, **Periodo**, filtri per
   argomento e vista **Per argomento**. Le categorie originali non devono cambiare.
5. Aprire un PDF originale e navigarne le pagine; provare zoom e **Salva una copia**
   annullando il selettore se non si desidera esportarlo. Il documento non deve
   essere ricreato da DiarioUp. Una scansione deve essere ricercabile dopo OCR;
   le sue date rimangono prudentemente **Da verificare**.
6. Attivare temporaneamente modalità aereo, chiudere e riaprire: lista, ricerca,
   calendario e PDF già scaricati devono restare consultabili. Ripristinare la
   connettività originale al termine. La coda deve riprendere automaticamente.
7. Nel **Calendario**, navigare i mesi, selezionare un giorno e aprire la relativa
   circolare o pagina PDF. Confrontare le date con l'originale: pubblicazione e
   firma non devono diventare scadenze. Verificare i periodi di chiusura e i casi
   segnalati come **Da verificare**.
8. Aprire le impostazioni notifiche della sezione: l'interruttore parte OFF.
   Attivarlo e concedere il permesso Android; controllare gli eventi futuri già
   presenti e quelli importati in seguito. Modificare l'anticipo da 3 a 0 e
   verificare che la data nel testo resti quella effettiva dell'evento.
9. Spegnere l'interruttore: annullare solo gli avvisi delle circolari. I promemoria
   dei compiti devono restare. Ripristinare l'impostazione desiderata dall'utente.
10. Quando è disponibile una scadenza adatta al collaudo, verificare ricezione
    con app chiusa, offline dopo la programmazione e dopo riavvio, e apertura
    della circolare dal tap. Non effettuare arresto forzato: Android può impedire
    gli allarmi finché non si riapre l'app. Le notifiche sono inesatte e possono
    essere ritardate dalle restrizioni di batteria del produttore.

Non eliminare dati del profilo reale per provare la pulizia: eseguire quel caso
soltanto con un profilo sintetico o un dispositivo dedicato. I test automatici
usano esclusivamente fixture sintetiche e non dimostrano l'accesso a DidUP reale.

Sul Galaxy S26, l'aggiornamento dalla 1.8.1 ha mantenuto il diario. Al collaudo
del 4 dicembre 2026 la Bacheca riportava 112 comunicazioni e 171 PDF offline.
Il calendario mostrava cinque giorni contrassegnati nella griglia visibile.
Dopo aver disattivato la rete e riaperto l'app, l'archivio riportava gli stessi
conteggi e un PDF originale si apriva correttamente. La connettività è stata
ripristinata al termine. La ricerca di una parola presente solo nel PDF è
coperta dal test dell'interfaccia con dati sintetici. Restano da verificare sul
telefono una scansione OCR reale e la consegna di una notifica dopo il riavvio.

Questa procedura valida le Fasi 1.4 e 1.5 su un telefono fisico Android 9 o
successivo. Usare esclusivamente account e dati per i quali si dispone
dell'autorizzazione. Password, token, cookie e chiavi di firma non devono essere
copiati nel report di test.

## 1. Preparazione

1. Installare Flutter e Android SDK, quindi verificare `flutter doctor`.
2. Sul telefono attivare **Opzioni sviluppatore** e **Debug USB**.
3. Collegare il telefono via USB, accettare l'impronta del computer e verificare
   che `adb devices` lo mostri come `device`.
4. Verificare che sia disponibile localmente il keystore descritto in
   `android/signing/README.md`. Il certificato deve usare l'identità pubblica
   prevista dal progetto; file privato e password non vanno inseriti nel
   repository.
5. Impostare nella sessione PowerShell le quattro variabili di firma:
   `DIARIOUP_ANDROID_KEYSTORE_PATH`,
   `DIARIOUP_ANDROID_KEYSTORE_PASSWORD`, `DIARIOUP_ANDROID_KEY_ALIAS` e
   `DIARIOUP_ANDROID_KEY_PASSWORD`.
6. Per la build `production`, impostare anche
   `DIDUP_OAUTH_CLIENT_ID`, `DIDUP_REDIRECT_URI` e `DIDUP_CLIENT_VERSION` con i
   valori approvati. Non usare parametri copiati dall'app ufficiale.

## 2. Creazione e installazione dell'APK

Da VS Code eseguire il task **DiarioUp: APK release per sideload**. In
alternativa, dalla radice del progetto:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tool\build_sideload_release.ps1 -Environment production
```

Lo script interrompe il processo se firma o configurazione DidUP mancano e
verifica l'APK con `apksigner`. L'artefatto finale si trova in
`dist/DiarioUp-<ambiente>-release-sideload.apk`.

Installare o aggiornare l'app:

```powershell
adb install -r .\dist\DiarioUp-production-release-sideload.apk
```

Per un collaudo da installazione pulita, prima disinstallare DiarioUp dal
telefono. Questa operazione elimina i dati locali dell'app: eseguirla soltanto
se non devono essere conservati.

L'installazione con `adb install` non richiede l'abilitazione delle origini
sconosciute. Se invece si apre l'APK da un file manager, Android richiede di
autorizzare **Installa app sconosciute** soltanto per quell'app sorgente. Il
Debug USB serve esclusivamente all'installazione e alla diagnostica via ADB,
non al normale funzionamento di DiarioUp.

## 3. Percorso funzionale

Registrare per ogni passaggio **OK**, **KO** e una nota priva di dati personali.

1. **Onboarding e accesso**
   - Aprire l'app e completare onboarding e login.
   - Verificare che il campo password non venga ripopolato dopo essere usciti e
     rientrati nell'app.
   - Chiudere e riaprire l'app: la sessione deve essere ripristinata. Alla
     scadenza dell'access token, il rinnovo OAuth deve avvenire senza password.
     Se il refresh token è revocato, verificare la richiesta di nuovo accesso
     lasciando consultabile il diario locale.
2. **Agenda e filtri**
   - Verificare le sezioni Oggi, Domani, Prossimi giorni e Senza scadenza.
   - Controllare le etichette `Oggi`, `Domani`, `Tra N giorni` e gli stati
     scaduti cambiando le date dei compiti manuali.
   - Alternare i filtri **Da fare** e **Completati** e verificare che nessun
     compito compaia nel gruppo errato.
3. **Checklist e Annulla**
   - Spuntare un compito e verificare il messaggio di conferma.
   - Toccare **Annulla** nello snackbar e verificare il ripristino immediato.
   - Spuntarlo di nuovo, chiudere e riaprire l'app: deve restare completato.
4. **Materie**
   - Aprire la scheda **Materie**.
   - Verificare colore, numero totale e numero di compiti da fare.
   - Espandere ogni materia e aprire uno dei compiti associati.
5. **Dettaglio compito**
   - Verificare testo completo, data sorgente, scadenza, origine e ultimo
     aggiornamento.
   - Inserire una nota personale, salvarla, chiudere e riaprire il dettaglio.
   - Eseguire una sincronizzazione: la nota e la checklist non devono cambiare.
6. **Inserimento manuale**
   - Creare una materia con un colore distinto.
   - Creare un compito manuale associato, con scadenza e nota.
   - Verificare la comparsa immediata sia in Agenda sia in Materie.
   - Attivare la modalità aereo, chiudere e riaprire l'app: materia, compito,
     nota e stato della checklist devono restare disponibili.
7. **Correzioni di interfaccia**
   - Nel dettaglio verificare, anche con testo grande e schermo stretto, che
     `Data sorgente`, `Scadenza`, `Origine` e `Ultimo aggiornamento` non siano
     spezzati a metà parola.
   - Spuntare un compito e, mentre lo snackbar è visibile, verificare che il
     pulsante **Salva nota** resti accessibile.
   - Aprire la tastiera nella nota personale, scorrere il contenuto e salvare:
     campo e pulsante non devono essere coperti.
   - Verificare nel launcher Android che sia mostrato il logo DiarioUp e non
     l'icona Flutter.

## 4. Promemoria locali

I promemoria sono disattivati per impostazione iniziale. Non deve comparire
alcuna richiesta di permesso durante onboarding o login.

1. Creare un compito non completato con scadenza domani. Aprire
   **Impostazioni**, attivare **Promemoria** e concedere il permesso quando
   Android lo richiede. Su Android 13 o successivo la richiesta runtime è
   obbligatoria; sulle versioni precedenti lo stato dipende dalle impostazioni
   di sistema.
2. Impostare temporaneamente l'orario a 2-5 minuti nel futuro, sempre fra le
   07:00 e le 20:59. Portare l'app in background e bloccare lo schermo. Gli
   allarmi sono intenzionalmente non esatti: con Doze o risparmio energetico la
   consegna può avvenire con alcuni minuti di ritardo.
3. Verificare che titolo e testo siano soltanto `DiarioUp` e
   `Hai attività da controllare in DiarioUp`: materia, testo del compito, nome
   dello studente e altri dati scolastici non devono apparire nella schermata
   bloccata.
4. Completare l'unico compito interessato prima dell'orario scelto: il relativo
   promemoria non deve arrivare. Annullare il completamento e verificare che la
   pianificazione venga ricreata.
5. Cambiare l'orario nelle impostazioni e ripetere la prova. Gli orari nella
   fascia di quiete 21:00-07:00 devono essere rifiutati.
6. Negare il permesso oppure disattivarlo dalle impostazioni Android. Agenda,
   checklist e sincronizzazione devono continuare a funzionare; DiarioUp deve
   mostrare lo stato negato e offrire l'apertura delle impostazioni di sistema,
   senza riproporre automaticamente il dialogo.
7. Riavviare il telefono con un promemoria futuro pianificato e verificare che
   venga ripristinato. Cambiare fuso orario, riaprire DiarioUp e verificare che
   l'orario resti riferito all'ora locale del dispositivo.
8. Verificare che compiti completati, scaduti o privi di scadenza non generino
   avvisi. Se il produttore applica restrizioni aggressive in background,
   annotare modello e impostazioni di risparmio energetico nel report.

## 5. Orario e aggiornamenti

1. Aprire la scheda **Orario** e verificare la griglia della classe 1B dal
   lunedì al venerdì, confrontandola con `Documenti/orario.txt`.
2. Toccare una lezione, assegnare una materia e un colore, quindi alternare
   **Professori** e **Materie**. Chiudere e riaprire l'app: la configurazione
   deve restare invariata anche in modalità aereo.
3. Scorrere la tabella sia in verticale sia in orizzontale su uno schermo
   piccolo. Il pulsante **X** deve chiudere la vista a tutto schermo e tornare
   al Diario.
4. In **Impostazioni**, verificare che **Controlla aggiornamenti** sia attivo
   per impostazione predefinita. Con rete assente, l'avvio non deve rallentare
   né mostrare errori bloccanti.
5. Quando su GitHub è pubblicata una versione con tag semantico superiore a
   quella installata (per esempio `v1.4.4`), riaprire l'app e verificare il
   dialogo con il collegamento alla pagina ufficiale della release.
   Disattivando il flag, il dialogo non deve più essere proposto.

## 6. Verifiche di qualità sul dispositivo

- Aumentare la dimensione del testo dalle impostazioni Android e controllare che
  i contenuti principali restino leggibili senza sovrapposizioni.
- Attivare la rimozione delle animazioni e verificare che il flusso resti
  comprensibile.
- Provare orientamento verticale, schermo piccolo e tema chiaro/scuro.
- Con TalkBack, verificare nomi e stato dei controlli della checklist, dei
  filtri e dei pulsanti di creazione.
- Disattivare la rete durante una sincronizzazione: i dati già presenti non
  devono scomparire e deve essere disponibile un'azione di nuovo tentativo.

## 7. Esito del collaudo

Annotare: modello telefono, versione Android, versione DiarioUp, ambiente,
data/ora, esito dei percorsi funzionali e dei promemoria, stato del permesso e
riferimento all'eventuale segnalazione. Allegare screenshot solo dopo aver
oscurato nomi, scuola, testi dei compiti e altri dati personali.

Il collaudo è superato quando non ci sono crash o perdite di dati, le operazioni
offline persistono dopo il riavvio, tutti i percorsi della sezione 3 risultano
OK e i casi permesso negato, consegna, completamento, reboot e cambio fuso della
sezione 4 sono stati verificati. Il collaudo DidUP deve usare esclusivamente un
account autorizzato e dati opportunamente minimizzati nel report.

## 8. Migrazione Famiglia Web — versione 1.8.1+19

Questa versione sostituisce le API mobile che restituiscono HTTP 503 con le API
Famiglia Web. I test automatici usano risposte sintetiche: il login e il rinnovo
effettivi devono essere confermati con un account autorizzato sul dispositivo.

1. Installare l'APK come aggiornamento, senza disinstallare la versione precedente.
   Verificare in **Info & Privacy** la versione **1.8.1+19**.
2. Riaprire l'app e controllare compiti, note, checklist e personalizzazioni già
   presenti. La conversione della sessione avviene alla prima richiesta di rete.
3. Sincronizzare e verificare i compiti con il registro ufficiale. Se Argo ha
   revocato il vecchio refresh token, eseguire una volta il login; non cancellare
   i dati dell'app per risolvere un errore temporaneo di rete.
4. Con un account genitore con più figli, verificare il profilo selezionato e la
   classe reale nell'intestazione del PDF. La conversione non deve selezionare
   automaticamente un altro figlio se quello precedente non è disponibile.
5. Chiudere e riaprire l'app anche dopo la scadenza dell'access token: se il
   refresh token è valido, sincronizzare senza reinserire la password.
6. Ripetere l'apertura in modalità aereo: i dati locali devono restare leggibili.
   Riattivare la rete e verificare il nuovo tentativo di sincronizzazione.

Verifica automatica del 21 novembre 2026: 116 test Flutter e 14 test Python
superati; analisi statica Dart senza segnalazioni. La verifica autenticata su
dispositivo rimane da eseguire.

Artefatto verificato: `dist/DiarioUp-1.8.1+19-release.apk` (73.317.245 byte).
SHA-256: `2b2ac1f0f95025eef423a2e4fc491261aa8b668000b185078a6927888fd7149c`.
Firma APK v2 valida, certificato identico alla release precedente, package
`it.diarioup.diarioup`, versionCode `19`, modalità debug disattivata.
Controllati endpoint Web nel binario, font Inter/Material, icona promemoria,
manifest degli asset nativi e librerie SQLite per le tre architetture;
nessun file di test o segreto nell'archivio.
