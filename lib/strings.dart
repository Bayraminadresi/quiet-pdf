/// App UI language. English is the default; Turkish can be chosen at first start or in Settings.
enum AppLang { en, tr }

/// All user-facing UI strings in English and Turkish.
class S {
  static AppLang lang = AppLang.en;

  static String _t(String en, String tr) => lang == AppLang.tr ? tr : en;

  static const String appName = 'Quiet PDF';
  static const String appVersion = '1.0.1';
  static const String githubUrl = 'https://github.com/Bayraminadresi/quiet-pdf';
  static const String license = 'MIT';

  // Common
  static String get ok => _t('OK', 'Tamam');
  static String get cancel => _t('Cancel', 'Vazgeç');
  static String get save => _t('Save', 'Kaydet');
  static String get delete => _t('Delete', 'Sil');
  static String get remove => _t('Remove', 'Kaldır');
  static String get settings => _t('Settings', 'Ayarlar');
  static String get copy => _t('Copy', 'Kopyala');
  static String get selectAll => _t('Select all', 'Tümünü seç');
  static String get copied => _t('Copied', 'Kopyalandı');
  static String get share => _t('Share', 'Paylaş');
  static String get lookUp => _t('Look up', 'Sözlükte bak');
  static String get searchWeb => _t('Search web', 'Web\'de ara');
  static String page(int n) => _t('Page $n', 'Sayfa $n');
  static String pageShort(int n) => _t('p. $n', 's. $n');
  static String pageOf(int n, int total) => _t('$n of $total', '$n / $total');

  // Language
  static String get language => _t('Language', 'Dil');
  static const String langEnglish = 'English';
  static const String langTurkish = 'Türkçe';
  static String get languageTitle => _t('Choose your language', 'Dilini seç');
  static String get languageText =>
      _t('You can change it later in Settings.', 'Daha sonra Ayarlar\'dan değiştirebilirsin.');

  // Home
  static String get recent => _t('Recent', 'Son açılanlar');
  static String get openPdf => _t('Open PDF', 'PDF aç');
  static String get homeTitle => _t('Read PDFs comfortably on your phone', 'PDF\'leri telefonunda rahatça oku');
  static String get homeText => _t(
    'Reading mode fits the text to your screen. Highlight, take notes and continue where you stopped.',
    'Okuma modu metni ekranına sığdırır. Vurgula, not al ve kaldığın yerden devam et.',
  );
  static String get tipShare =>
      _t('Or from any app: Open with / Share → Quiet PDF', 'Ya da herhangi bir uygulamadan: Birlikte aç / Paylaş → Quiet PDF');
  static String get tipOffline =>
      _t('Works fully offline. The app has no internet access.', 'Tamamen çevrimdışı çalışır. Uygulamanın internet erişimi yok.');
  static String get tipNoAds => _t('No ads, no account, no tracking.', 'Reklam yok, hesap yok, takip yok.');
  static String get opening => _t('Opening…', 'Açılıyor…');
  static String get openFailed => _t('This file could not be opened.', 'Bu dosya açılamadı.');
  static String get notPdf => _t('This file is not a PDF.', 'Bu dosya bir PDF değil.');
  static String get fileMissing =>
      _t('The copy of this PDF is gone. Open it again from your files.', 'Bu PDF\'in kopyası yok. Dosyalarından yeniden aç.');
  static String get removeFromList => _t('Remove from list', 'Listeden kaldır');
  static String get removeTitle => _t('Remove from list?', 'Listeden kaldırılsın mı?');
  static String get removeText => _t(
    'The app\'s copy of this PDF is deleted. Your original file is not touched. '
        'Highlights and bookmarks are kept for when you open it again.',
    'Uygulamadaki kopya silinir, asıl dosyana dokunulmaz. '
        'Vurgular ve yer imleri, yeniden açtığında kullanılmak üzere saklanır.',
  );
  static String get removeWithNotes => _t('Also delete highlights and bookmarks', 'Vurguları ve yer imlerini de sil');
  static String progress(int page, int total) => _t('Page $page of $total', 'Sayfa $page / $total');
  static String notesCount(int highlights, int bookmarks) {
    final parts = <String>[];
    if (highlights > 0) parts.add(_t(highlights == 1 ? '1 highlight' : '$highlights highlights', '$highlights vurgu'));
    if (bookmarks > 0) parts.add(_t(bookmarks == 1 ? '1 bookmark' : '$bookmarks bookmarks', '$bookmarks yer imi'));
    return parts.join(' · ');
  }

  // Password
  static String get passwordTitle => _t('Password protected', 'Parola korumalı');
  static String get passwordText => _t('Enter the password to open this PDF.', 'Bu PDF\'i açmak için parolayı gir.');
  static String get passwordWrong => _t('Wrong password. Try again.', 'Parola yanlış. Tekrar dene.');
  static String get password => _t('Password', 'Parola');
  static String get open => _t('Open', 'Aç');

  // Viewer
  static String get search => _t('Search', 'Ara');
  static String get searchHint => _t('Search in document', 'Belgede ara');
  static String get noMatches => _t('No matches', 'Sonuç yok');
  static String get searching => _t('Searching…', 'Aranıyor…');
  static String get readingMode => _t('Reading mode', 'Okuma modu');
  static String get pageMode => _t('Page view', 'Sayfa görünümü');
  static String get bookmarkAdd => _t('Bookmark this page', 'Bu sayfaya yer imi koy');
  static String get bookmarkRemove => _t('Remove bookmark', 'Yer imini kaldır');
  static String get bookmarkAdded => _t('Bookmark added', 'Yer imi eklendi');
  static String get contentsAndNotes => _t('Contents & notes', 'İçindekiler ve notlar');
  static String get goToPage => _t('Go to page', 'Sayfaya git');
  static String goToPageHint(int total) => _t('1 – $total', '1 – $total');
  static String get pageColor => _t('Page color', 'Sayfa rengi');
  static String get colorNormal => _t('Normal', 'Normal');
  static String get colorSepia => _t('Sepia', 'Sepya');
  static String get colorNight => _t('Night', 'Gece');
  static String get loadFailed => _t('This PDF could not be displayed.', 'Bu PDF gösterilemedi.');

  // Highlights
  static String get highlight => _t('Highlight', 'Vurgula');
  static String get highlightNote => _t('Add note', 'Not ekle');
  static String get highlightSaved => _t('Highlighted', 'Vurgulandı');
  static String get editHighlight => _t('Highlight', 'Vurgu');
  static String get note => _t('Note', 'Not');
  static String get noteHint => _t('Write a note (optional)', 'Not yaz (isteğe bağlı)');
  static String get deleteHighlight => _t('Delete highlight', 'Vurguyu sil');
  static String get highlightDeleted => _t('Highlight deleted', 'Vurgu silindi');
  static String get undo => _t('Undo', 'Geri al');
  static String get noTextToHighlight => _t(
    'This page has no selectable text (it is probably a scanned image).',
    'Bu sayfada seçilebilir metin yok (büyük olasılıkla taranmış bir görüntü).',
  );

  // Contents & notes sheet
  static String get contents => _t('Contents', 'İçindekiler');
  static String get highlights => _t('Highlights', 'Vurgular');
  static String get bookmarks => _t('Bookmarks', 'Yer imleri');
  static String get noContents => _t('This PDF has no table of contents.', 'Bu PDF\'te içindekiler bölümü yok.');
  static String get noHighlights => _t(
    'No highlights yet. Press and hold on text, then choose Highlight.',
    'Henüz vurgu yok. Metne basılı tut, sonra Vurgula\'yı seç.',
  );
  static String get noBookmarks =>
      _t('No bookmarks yet. Use the bookmark button at the top.', 'Henüz yer imi yok. Üstteki yer imi düğmesini kullan.');
  static String get export => _t('Export', 'Dışa aktar');
  static String get exportSave => _t('Save as Markdown file', 'Markdown dosyası olarak kaydet');
  static String get exportShare => _t('Share as text', 'Metin olarak paylaş');
  static String get exportSaved => _t('Saved', 'Kaydedildi');
  static String get exportFailed => _t('Could not save the file', 'Dosya kaydedilemedi');
  static String get exportEmpty => _t('There is nothing to export yet.', 'Henüz dışa aktarılacak bir şey yok.');
  static String get mdHighlights => _t('Highlights', 'Vurgular');
  static String get mdBookmarks => _t('Bookmarks', 'Yer imleri');
  static String get mdNote => _t('Note', 'Not');
  static String mdExported(String date) => _t('Exported from Quiet PDF on $date', 'Quiet PDF ile $date tarihinde dışa aktarıldı');

  // Reading mode
  static String get textSize => _t('Text size', 'Yazı boyutu');
  static String get noTextOnPage => _t(
    'No text on this page. It is probably a scanned image or a drawing.',
    'Bu sayfada metin yok. Büyük olasılıkla taranmış bir görüntü ya da çizim.',
  );
  static String get noTextAtAll => _t(
    'This PDF has no text that can be reflowed. It is probably scanned. Use page view instead.',
    'Bu PDF\'te yeniden düzenlenebilecek metin yok. Büyük olasılıkla taranmış. Sayfa görünümünü kullan.',
  );
  static String get readingModeTip => _t(
    'Reading mode shows only the text, sized for your screen. Tables, images and some layouts '
        'may look different than on the page.',
    'Okuma modu yalnız metni ekranına göre gösterir. Tablolar, görseller ve bazı düzenler '
        'sayfadakinden farklı görünebilir.',
  );
  static String get gotIt => _t('Got it', 'Anladım');

  // Tour
  static String get tourSkip => _t('Skip', 'Geç');
  static String get tourNext => _t('Next', 'İleri');
  static String get tourStart => _t('Start', 'Başla');
  static String get tour1Title => _t('Read PDFs that fit your phone', 'PDF\'leri telefonuna sığdır');
  static String get tour1Text => _t(
    'Reading mode takes the text out of the page and lays it out again for your screen. '
        'No more zooming and scrolling sideways.',
    'Okuma modu metni sayfadan alıp ekranına göre yeniden dizer. '
        'Yakınlaştırmaya ve yana kaydırmaya gerek kalmaz.',
  );
  static String get tour2Title => _t('Highlight and take notes', 'Vurgula, not al');
  static String get tour2Text => _t(
    'Press and hold on text to highlight it or add a note. Export everything as a Markdown file.',
    'Metne basılı tutarak vurgula ya da not ekle. Hepsini Markdown dosyası olarak dışa aktar.',
  );
  static String get tour3Title => _t('Easy on the eyes', 'Gözünü yormaz');
  static String get tour3Text => _t(
    'Night and sepia pages, search, contents and bookmarks. Every PDF opens where you stopped.',
    'Gece ve sepya sayfa, arama, içindekiler ve yer imleri. Her PDF kaldığın yerden açılır.',
  );
  static String get privacyTitle => _t('Your files stay with you', 'Dosyaların sende kalır');
  static String get privacyNoInternet => _t(
    'No internet permission: the app cannot send anything anywhere.',
    'İnternet izni yok: uygulama hiçbir yere bir şey gönderemez.',
  );
  static String get privacyNoTracking =>
      _t('No account, no ads, no analytics, no trackers.', 'Hesap yok, reklam yok, analitik yok, izleyici yok.');
  static String get privacyNoPermissions => _t(
    'No permissions. You pick PDFs with Android\'s own file picker.',
    'İzin yok. PDF\'leri Android\'in kendi dosya seçicisiyle seçersin.',
  );
  static String get privacyNoBackup =>
      _t('App data is not copied to cloud backups.', 'Uygulama verisi bulut yedeklerine kopyalanmaz.');
  static String get privacyOpenSource =>
      _t('Open source: anyone can check the code.', 'Açık kaynak: kodu herkes inceleyebilir.');

  // Settings
  static String get reading => _t('Reading mode', 'Okuma modu');
  static String get showTour => _t('Show the tour again', 'Tanıtımı tekrar göster');
  static String get shareApp => _t('Share the app', 'Uygulamayı paylaş');
  static String get shareAppLink => _t('Share download link', 'İndirme bağlantısını paylaş');
  static String get shareAppApk => _t('Send the app file (APK)', 'Uygulama dosyasını (APK) gönder');
  static String get shareAppApkSub =>
      _t('Works without internet: Quick Share, Bluetooth', 'İnternetsiz çalışır: Quick Share, Bluetooth');
  static String get shareAppText => _t(
    'Quiet PDF is a PDF reader with a reading mode that fits text to your phone, plus highlights and notes. '
        'Fully offline: $githubUrl',
    'Quiet PDF, metni telefon ekranına sığdıran okuma modu, vurgu ve notlarıyla bir PDF okuyucu. '
        'Tamamen çevrimdışı: $githubUrl',
  );
  static String get shareFailed => _t('Could not share', 'Paylaşılamadı');
  static String get appearance => _t('Appearance', 'Görünüm');
  static String get theme => _t('Theme', 'Tema');
  static String get themeSystem => _t('System', 'Sistem');
  static String get themeLight => _t('Light', 'Açık');
  static String get themeDark => _t('Dark', 'Koyu');
  static String get storage => _t('Storage', 'Depolama');
  static String storageText(String size, int count) => _t(
    'Copies of opened PDFs: $size ($count files)',
    'Açılan PDF\'lerin kopyaları: $size ($count dosya)',
  );
  static String get storageWhy => _t(
    'The app keeps its own copy so it can reopen a PDF from the list, even after the app that sent it is gone.',
    'Uygulama, listeden yeniden açabilmek için kendi kopyasını tutar; PDF\'i gönderen uygulama kapansa bile.',
  );
  static String get clearAll => _t('Clear list and copies', 'Listeyi ve kopyaları temizle');
  static String get clearAllTitle => _t('Clear everything?', 'Her şey temizlensin mi?');
  static String get clearAllText => _t(
    'The recent list, all copies, highlights and bookmarks are deleted. Your original files are not touched.',
    'Son açılanlar listesi, tüm kopyalar, vurgular ve yer imleri silinir. Asıl dosyalarına dokunulmaz.',
  );
  static String get cleared => _t('Cleared', 'Temizlendi');
  static String get about => _t('About', 'Hakkında');
  static String get version => _t('Version', 'Sürüm');
  static String get sourceCode => _t('Source code', 'Kaynak kodu');
}
