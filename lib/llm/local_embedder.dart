import 'package:flutter_edge_ai/flutter_edge_ai.dart' as edge;

import 'local_llm.dart';

/// The on-device embedding model (EmbeddingGemma 2, multilingual).
///
/// Separate from the chat model: both stay loaded.
class LocalEmbedder {
  edge.EmbeddingModel? _model;
  String modelName = '';

  bool get isLoaded => _model != null;

  Future<void> loadFile(String path) async {
    await close();
    await edge.FlutterEdgeAi.installEmbedder().modelFromFile(path).install();
    _model = await edge.FlutterEdgeAi.getActiveEmbedder();
    modelName = path.split('/').last;
  }

  /// Fails with [PromptTooLong] when [text] is longer than the search model
  /// can read (1024 tokens, with its task prefix).
  Future<List<double>> query(String text) async {
    try {
      return await _model!.embed(
        edge.EmbeddingInput.text(text),
        taskType: edge.TaskType.retrievalQuery,
      );
    } on edge.EmbeddingInputTooLongException catch (e) {
      throw PromptTooLong('$e');
    }
  }

  Future<List<List<double>>> documents(List<String> texts) => _model!.embedAll([
    for (final t in texts) edge.EmbeddingInput.text(t),
  ], taskType: edge.TaskType.retrievalDocument);

  Future<void> close() async {
    await _model?.close();
    _model = null;
  }
}
