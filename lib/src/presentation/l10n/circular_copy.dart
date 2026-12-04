import '../../domain/circulars/circular.dart';

abstract final class CircularCopy {
  static const title = 'Circolari';
  static const chronological = 'Recenti';
  static const topics = 'Argomento';
  static const expired = 'Scaduti';
  static const noExpired = 'Nessuna circolare scaduta.';
  static const deleteSelected = 'Elimina selezionate';
  static const deleteAllExpired = 'Elimina tutte le scadute';
  static const deleteOnDevice = 'Elimina dal telefono';
  static const cancel = 'Annulla';
  static const deleteError = 'Eliminazione non riuscita. Riprova.';
  static String confirmLocalDeletion(int count) =>
      'Le circolari selezionate ($count) e i relativi allegati saranno rimossi '
      'solo da questo telefono per liberare spazio. Nessun dato sarà inviato '
      'a DidUP e nessun contenuto sarà cancellato dal portale.';
  static String deleted(int count) => count == 1
      ? 'Circolare rimossa dal telefono.'
      : '$count circolari rimosse dal telefono.';
  static const calendar = 'Calendario';
  static const search = 'Cerca anche nel testo degli allegati';
  static const clearSearch = 'Cancella ricerca';
  static const unread = 'Da leggere';
  static const saved = 'Salvate';
  static const category = 'Categoria';
  static const noCategory = 'Senza categoria';
  static const all = 'Tutte';
  static const period = 'Periodo';
  static const resetPeriod = 'Tutti i periodi';
  static const empty =
      'Nessuna comunicazione ancora archiviata per questo profilo.';
  static const noResults = 'Nessuna corrispondenza nei contenuti indicizzati.';
  static const searchError = 'Ricerca locale non disponibile. Riprova.';
  static String archiveSummary(int notices, int attachments) =>
      '$notices comunicazioni archiviate · $attachments allegati disponibili offline';
  static const syncError =
      'Sincronizzazione circolari non riuscita. I contenuti già presenti sono conservati.';
  static const sync = 'Aggiorna circolari';
  static const scope =
      'Bacheca e Bacheca alunno del profilo attivo. Gli stati Letta e Salvata valgono solo in DiarioUp.';
  static const partial =
      'Alcuni allegati non sono ancora ricercabili. La ricerca potrebbe essere incompleta.';
  static const queued = 'In coda: download automatico';
  static const downloading = 'Download ed elaborazione in corso';
  static const indexed = 'Disponibile offline e ricercabile';
  static const unreadable = 'Allegato disponibile, testo non indicizzato';
  static const unsupported = 'Anteprima non disponibile per questo formato.';
  static const failed = 'Download o elaborazione non riusciti';
  static const retry = 'Riprova';
  static const openAttachment = 'Apri allegato';
  static const workbookError = 'Impossibile leggere il foglio di calcolo.';
  static const emptySheet = 'Il foglio non contiene celle compilate.';
  static const chooseSheet = 'Foglio';
  static const documentSection = 'Sezione';
  static const archiveEntry = 'File nell’archivio';
  static const documentNoText =
      'Nessun testo leggibile. Puoi salvare l’originale.';
  static const imageError = 'Impossibile aprire questa immagine.';
  static String sectionNumber(int number) => 'Sezione $number';
  static String attachmentPosition(
    CircularAttachment? attachment,
    int number,
  ) => switch (attachment?.format) {
    CircularAttachmentFormat.xlsx => 'foglio $number',
    CircularAttachmentFormat.pdf || null => 'pagina $number',
    CircularAttachmentFormat.jpeg || CircularAttachmentFormat.png => 'immagine',
    CircularAttachmentFormat.zip =>
      attachment?.pages
              .where((page) => page.number == number)
              .firstOrNull
              ?.label ??
          'file $number',
    _ => 'sezione $number',
  };
  static const saveCopy = 'Salva una copia';
  static const localRead = 'Letta in DiarioUp';
  static const markUnread = 'Segna da leggere';
  static const markRead = 'Segna letta';
  static const save = 'Salva in DiarioUp';
  static const unsave = 'Rimuovi dalle salvate';
  static const officialRead =
      'Argo richiede una presa visione ufficiale: effettuala sul portale. Aprire qui non la conferma.';
  static const officialAdhesion =
      'Argo richiede un’adesione ufficiale: gestiscila sul portale.';
  static const attachments = 'Allegati originali';
  static const events = 'Date operative';
  static const review = 'Da verificare · nessuna notifica automatica';
  static const confirmDate = 'Imposta data certa';
  static const confirmedDate = 'Data confermata in DiarioUp';
  static const openNotice = 'Apri circolare';
  static const cancelled = 'Annullato';
  static const notificationTitle = 'Notifiche delle circolari';
  static const notificationBody =
      'Un’unica impostazione per tutte le date certe del profilo attivo.';
  static const advance = 'Anticipo per tutte le date';
  static const sameDay = '0 = il giorno stesso';
  static const denied =
      'Permesso notifiche negato: gli avvisi non saranno inviati. Puoi abilitarlo nelle impostazioni Android.';
  static const operationError =
      'Operazione non riuscita. I dati locali restano disponibili.';
  static const pdfError = 'Impossibile aprire questa pagina PDF.';
  static const noEvents = 'Nessuna data certa per il giorno selezionato.';
  static const noCertainDates =
      'Nessuna data operativa certa nei documenti indicizzati.';
  static String goToDate(String date) => 'Vai a $date';
  static String reviewCount(int count) => 'Date da verificare ($count)';
  static const previousMonth = 'Mese precedente';
  static const nextMonth = 'Mese successivo';
}
