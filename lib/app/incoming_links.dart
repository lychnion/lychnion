part of 'app_shell.dart';

/// Links opened from outside the app: a base's QR code, a catalog or
/// publisher link, or a phone nearby that shares its downloads.
mixin _IncomingLinks on State<AppShell> {
  DownloadManager? get _downloads;
  FactStore get _facts;
  set _tab(int value);
  void _openDownloads();
  void _openSettings();

  bool _asking = false;

  /// A scanned lychnion://base link: ask, then connect. The same link can
  /// arrive twice (at launch and from the stream): ask only once.
  Future<void> _openLink(Uri uri) async {
    if (ShareLink.fromUri(uri) case final share?) {
      await _receiveShare(share);
      return;
    }
    if (CatalogLink.fromUri(uri) case final catalog?) {
      final dm = _downloads;
      // At a cold start Downloads may not be ready yet: ask once it is.
      if (dm == null) {
        _pendingCatalog = catalog;
        return;
      }
      if (!mounted || _asking) return;
      _asking = true;
      try {
        await followCatalog(context, dm, catalog);
      } finally {
        _asking = false;
      }
      return;
    }
    if (PublisherLink.fromUri(uri) case final publisher?) {
      final dm = _downloads;
      // At a cold start Downloads may not be ready yet: ask once it is.
      if (dm == null) {
        _pendingPublisher = publisher;
        return;
      }
      if (!mounted || _asking) return;
      _asking = true;
      try {
        await addPublisher(context, dm, publisher);
      } finally {
        _asking = false;
      }
      return;
    }
    final link = BaseLink.fromUri(uri);
    if (link == null || !mounted || _asking) return;
    // Already connected, and nothing new: a QR code with the key of a base
    // connected by address or found on the Wi-Fi pins that key, and one
    // saying the base signs is taken too. A key not trusted yet is asked
    // about again: the user may compare its code now. So is one whose
    // trust ends soon (#120).
    final s = widget.settings;
    if (link.changesNothing(
      url: s.baseUrl,
      key: s.baseKey,
      signedKey: s.baseSignedKey,
      keyTrusted: switch (_facts.trust) {
        null => true,
        final t => t.trustsKey(link.key) && t.endsSoon(link.key) == null,
      },
    )) {
      return;
    }
    _asking = true;
    try {
      final consent = await confirmBase(context, link);
      if (consent == null) return;
      await widget.settings.setBase(
        link.url,
        name: link.name,
        key: link.key,
        signs: link.signs,
      );
      // Only after the user compared the key's code with the base's
      // screen: the link alone may come from a web page (#63).
      final key = link.key;
      if (consent.trust && key != null) {
        await trustBaseKey(
          key,
          name: link.name ?? link.url.replaceFirst('http://', ''),
          facts: _facts,
        );
        _tellOtherBases(key);
      }
      if (mounted) setState(() => _tab = 0);
    } finally {
      _asking = false;
    }
  }

  /// The base [key] is trusted now. An older one may have been replaced or
  /// stolen: its notices still count, so the user is told where to remove
  /// it. Not here: someone showing a stolen base could use a question at
  /// this moment to get the real one removed (#120).
  void _tellOtherBases(String key) {
    final others = _facts.trust
        ?.keysOf(TrustedKeyKind.base)
        .where((k) => !k.ended && !samePublicKey(k.keyText, key));
    if (!mounted || others == null || others.isEmpty) return;
    _tellAboutBases(context.l10n.baseTrustOthers);
  }

  /// Shows [text] with a button to Settings, where the bases are listed.
  void _tellAboutBases(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(text),
          duration: const Duration(seconds: 12),
          action: SnackBarAction(
            label: context.l10n.settings,
            onPressed: _openSettings,
          ),
        ),
      );

  /// A publisher link that arrived before Downloads was ready.
  PublisherLink? _pendingPublisher;

  /// A catalog link that arrived before Downloads was ready.
  CatalogLink? _pendingCatalog;

  /// A phone nearby shares its downloads: ask, then show what it offers in
  /// Downloads. Records and files are checked as for any download.
  Future<void> _receiveShare(ShareLink link) async {
    final dm = _downloads;
    if (dm == null || !mounted || _asking) return;
    _asking = true;
    try {
      final l = context.l10n;
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          icon: const Icon(Icons.share_rounded),
          title: Text(l.shareReceiveTitle),
          content: Text(
            l.shareReceiveBody(link.url.replaceFirst('http://', '')),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(l.shareReceiveShow),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      final url = Uri.parse(link.url).resolve('/catalog.json');
      final offered = await dm.addCatalogFrom(url);
      if (!mounted) return;
      // Count only what this phone does not have yet.
      final n = offered == null ? 0 : dm.newItemsAt(url);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            offered == null
                ? l.shareReceiveNone
                : n == 0
                ? l.shareReceiveNothingNew
                : l.shareReceiveFound(n),
          ),
        ),
      );
      if (offered != null) _openDownloads();
    } finally {
      _asking = false;
    }
  }
}
