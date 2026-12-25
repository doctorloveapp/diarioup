# DiarioUp — Manuale per l'utente finale

DiarioUp raccoglie i compiti in un diario semplice, consultabile anche senza
connessione. È un'app indipendente e non ufficiale: i dati originali su Argo non
vengono modificati.

## Installazione

DiarioUp richiede Android 9 o successivo. Scarica l'APK ricevuto dal team di
test, aprilo dal gestore file e conferma l'installazione. Se Android mostra
**Installa app sconosciute**, abilita l'autorizzazione solo per l'app con cui hai
aperto il file; puoi revocarla subito dopo.

Se una versione precedente è già installata, l'aggiornamento conserva i dati
solo quando l'APK usa la stessa firma. Non disinstallare l'app se vuoi conservare
compiti manuali, note e preferenze.

## Primo accesso

1. Apri DiarioUp e completa la schermata di benvenuto.
2. Inserisci codice scuola, nome utente e password DidUP.
3. Se l'account contiene più studenti, scegli il profilo da visualizzare.

La password è usata esclusivamente per verificare l'accesso con DidUP e non
viene salvata. Credenziali errate o un servizio non raggiungibile non consentono
di entrare nell'app.

## Agenda e compiti

La scheda **Agenda** divide i compiti in Oggi, Domani, Prossimi giorni, Scaduti
e Senza scadenza. Usa la ricerca e i filtri **Da fare** e **Completati** per
ridurre l'elenco.

- Tocca un compito per leggere testo completo, materia, date e origine.
- Usa la casella di spunta per completarlo. Subito dopo puoi scegliere
  **Annulla**.
- Nel dettaglio puoi aggiungere una nota personale e salvarla.
- Il pulsante **+** crea un compito manuale; nella scheda **Materie** crea una
  nuova materia.

Note, compiti manuali e checklist rimangono disponibili offline e non vengono
sovrascritti dalla sincronizzazione.

## Materie e personalizzazione

La scheda **Materie** raggruppa i compiti e mostra quanti ne restano. In
**Impostazioni → Personalizzazione** puoi scegliere dalla galleria una foto
profilo e uno sfondo. Le immagini vengono ridimensionate e conservate solo
nell'area privata dell'app.

## Promemoria

In **Impostazioni → Promemoria** attiva gli avvisi e scegli l'orario quotidiano
(predefinito 18:00). Android 13 o successivo chiede il permesso notifiche solo
quando abiliti la funzione. Se lo neghi, il resto dell'app continua a
funzionare. Per tutelare la privacy, la notifica non mostra testo del compito o
dati dello studente nella schermata bloccata.

## Condividere i compiti

Tocca l'icona **Condividi** nella Dashboard, poi scegli:

- **Settimana corrente** (da lunedì a domenica);
- **Settimana prossima** (dal prossimo lunedì alla domenica successiva);
- **Settimane future** (tutti i compiti con scadenza da oggi in poi);
- **Giorno specifico**;
- **Materia specifica**: seleziona una o più materie con le caselle, oppure usa
  **Seleziona tutte** / **Deseleziona tutte**.

Con **Crea e condividi PDF** si apre il menu di sistema per WhatsApp, email o altre
app. Per le materie il PDF contiene sezioni separate con tutti i compiti,
senza limiti di data: passati, presenti, futuri e senza scadenza, anche completati.
Il titolo indica **Tutte le settimane · Intero storico · Creato il GG/MM/AAAA**;
la data indica quando hai generato il PDF, non un limite ai compiti inclusi.
Nell'intestazione trovi anche la classe e la sezione del profilo scelto, per
esempio **Classe I B**. Se Argo non le ha ancora fornite e sei offline, compare
**Classe non disponibile**: riprova la condivisione quando sei connesso.
Anche il nome del file
contiene **intero_storico**. Settimana e Giorno restano cronologici.
Le note personali non
vengono mai condivise. Il PDF temporaneo viene
cancellato dopo la condivisione.

## Privacy, backup e diagnostica

Apri **Impostazioni → Info & Privacy** per:

- leggere l'informativa privacy locale e la versione dell'app;
- usare **Esporta dati** e condividere un backup JSON di tutti i compiti del
  profilo attivo, inclusi quelli completati;
- consultare gli ultimi 10 errori tecnici minimizzati, privi di password,
  contenuti scolastici e identificativi personali;
- usare **Elimina tutti i dati DiarioUp**.

La cancellazione elimina dal dispositivo database locale, sessione, immagini,
promemoria, export temporanei e chiave di cifratura. È definitiva per i dati
creati solo in DiarioUp, ma non cancella né modifica ciò che è presente su Argo.

## Se qualcosa non funziona

Controlla la connessione, prova di nuovo la sincronizzazione e riapri l'app. Se
il problema continua, crea una segnalazione nelle
[GitHub Issues](https://github.com/doctorloveapp/diarioup/issues) indicando
versione dell'app, modello del telefono, versione del sistema e passaggi per
riprodurlo. Puoi riportare la voce del Log di diagnostica.

Non condividere mai password, cookie, token, codice scuola, nomi, testi dei
compiti o screenshot non oscurati.
