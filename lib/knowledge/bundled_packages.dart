import '../download/download_store.dart';
import 'knowledge_package.dart';

/// Knowledge packages built into the app (`assets/packages/<id>.sqlite`).
/// A download from the catalog replaces the built-in copy, unless the
/// built-in copy is newer (DownloadStore.bundledPackageSource).
const bundledPackages = [
  'jp.bousai.core',
  'jp.bousai.recovery',
  'jp.bousai.snow',
  'jp.outdoor.hiking',
  'intl.firstaid.basics',
];

/// The built-in packages as Ask uses them: a download of one, or the
/// built-in copy.
Future<List<PackageInfo>> builtInPackageInfo({DownloadStore? from}) async {
  final store = from ?? await DownloadStore.instance();
  return [
    for (final id in bundledPackages)
      KnowledgePackage.readInfo(
        (await store.bundledPackageSource(id, '$id.sqlite')).path,
      ),
  ];
}
