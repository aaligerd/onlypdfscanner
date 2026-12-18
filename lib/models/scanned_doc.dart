import 'package:intl/intl.dart';

/// Represents a locally saved scanned or processed PDF document.
class ScannedDoc {
  const ScannedDoc({
    this.id,
    required this.title,
    required this.filePath,
    required this.thumbnailPath,
    required this.pageCount,
    required this.fileSizeBytes,
    required this.createdAt,
    this.isLocked = false,
  });

  final int? id;
  final String title;
  final String filePath;
  final String thumbnailPath;
  final int pageCount;
  final int fileSizeBytes;
  final DateTime createdAt;
  final bool isLocked;

  /// Formats metadata for list cards, e.g. `Dec 18 • 2 pages • 840 KB`.
  String get formattedMetadata {
    final dateLabel = DateFormat('MMM d').format(createdAt);
    final pageLabel = pageCount == 1 ? '1 page' : '$pageCount pages';
    final sizeLabel = formatFileSize(fileSizeBytes);
    final prefix = isLocked ? 'Locked • ' : '';
    return '$prefix$dateLabel • $pageLabel • $sizeLabel';
  }

  ScannedDoc copyWith({
    int? id,
    String? title,
    String? filePath,
    String? thumbnailPath,
    int? pageCount,
    int? fileSizeBytes,
    DateTime? createdAt,
    bool? isLocked,
  }) {
    return ScannedDoc(
      id: id ?? this.id,
      title: title ?? this.title,
      filePath: filePath ?? this.filePath,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      pageCount: pageCount ?? this.pageCount,
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
      createdAt: createdAt ?? this.createdAt,
      isLocked: isLocked ?? this.isLocked,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'title': title,
      'file_path': filePath,
      'thumbnail_path': thumbnailPath,
      'page_count': pageCount,
      'file_size_bytes': fileSizeBytes,
      'created_at': createdAt.millisecondsSinceEpoch,
      'is_locked': isLocked ? 1 : 0,
    };
  }

  factory ScannedDoc.fromMap(Map<String, dynamic> map) {
    return ScannedDoc(
      id: map['id'] as int?,
      title: map['title'] as String,
      filePath: map['file_path'] as String,
      thumbnailPath: map['thumbnail_path'] as String,
      pageCount: map['page_count'] as int,
      fileSizeBytes: map['file_size_bytes'] as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      isLocked: (map['is_locked'] as int? ?? 0) == 1,
    );
  }

  /// Formats byte sizes cleanly into B, KB, or MB.
  static String formatFileSize(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    }
    final kb = bytes / 1024;
    if (kb < 1024) {
      return '${kb.round()} KB';
    }
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(1)} MB';
  }
}
