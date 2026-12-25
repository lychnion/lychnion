import '../download/download_store.dart';
import 'knowledge_package.dart';

/// Knowledge packages built into the app (`assets/packages/<id>.sqlite`).
/// A download from the catalog replaces the built-in copy, unless the
/// built-in copy is newer or the download cannot be opened
/// (DownloadStore.bundledPackageSource).
const bundledPackages = [
  'jp.bousai.core',
  'jp.bousai.recovery',
  'jp.bousai.snow',
  'jp.outdoor.hiking',
  'intl.firstaid.basics',
];

/// The built-in packages as Ask uses them: a download of one, or the
/// built-in copy. One that cannot be read is left out, as in Ask; the
/// others still show their notices and versions.
Future<List<PackageInfo>> builtInPackageInfo({DownloadStore? from}) async {
  final store = from ?? await DownloadStore.instance();
  final infos = <PackageInfo>[];
  for (final id in bundledPackages) {
    try {
      final src = await store.bundledPackageSource(id, '$id.sqlite');
      infos.add(KnowledgePackage.readInfo(src.path));
    } on Object {
      // Left out; Ask logs it when it skips the guide.
    }
  }
  return infos;
}
