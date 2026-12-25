import 'knowledge_package.dart';

/// Opens the guide [id] at [path] for Ask, or null when it cannot be opened:
/// one broken file must not stop answers from the others.
///
/// Without [safetyLines] its safety lines are left out, also those of the
/// table `guarded_alerts`: only a signer that may sign safety lines supplies
/// them (lychnion/lychnion#66, #125). [log] is told why ([noLinesReason]).
KnowledgePackage? openGuide(
  String id,
  String path, {
  required bool safetyLines,
  required String signer,
  required void Function(Map<String, Object?>) log,
  String? signerKeyId,
  String? noLinesReason,
}) {
  try {
    final p = KnowledgePackage.open(
      path,
      signer: signer,
      signerKeyId: signerKeyId,
    );
    if (safetyLines || p.alerts.isEmpty) return p;
    log({
      'event': 'package_alerts_ignored',
      'id': id,
      'alerts': p.alerts.length,
      'reason': ?noLinesReason,
    });
    return p.withoutAlerts();
  } on Object catch (e) {
    log({'event': 'package_skipped', 'id': id, 'error': '$e'});
    return null;
  }
}
