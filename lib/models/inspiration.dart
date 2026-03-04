// 灵感数据模型 - 手写 Dart 实体类（无需代码生成）
class Inspiration {
  final int id;
  final String content;
  final String preview;
  final String audioPath;
  final String timestamp;

  const Inspiration({
    required this.id,
    required this.content,
    required this.preview,
    this.audioPath = '',
    required this.timestamp,
  });

  factory Inspiration.fromMap(Map<String, dynamic> map) {
    return Inspiration(
      id: map['id'] as int,
      content: map['content'] as String? ?? '',
      preview: map['preview'] as String? ?? '',
      audioPath: map['audio_path'] as String? ?? '',
      timestamp: map['timestamp'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'content': content,
        'preview': preview,
        'audio_path': audioPath,
        'timestamp': timestamp,
      };

  Inspiration copyWith({
    int? id,
    String? content,
    String? preview,
    String? audioPath,
    String? timestamp,
  }) {
    return Inspiration(
      id: id ?? this.id,
      content: content ?? this.content,
      preview: preview ?? this.preview,
      audioPath: audioPath ?? this.audioPath,
      timestamp: timestamp ?? this.timestamp,
    );
  }

  @override
  String toString() => 'Inspiration(id: $id, preview: $preview, timestamp: $timestamp)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Inspiration && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
