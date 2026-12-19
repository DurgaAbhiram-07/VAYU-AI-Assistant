import 'image_model_info.dart';

class ImageGenerationRecord {
  final String id;
  final String userId;
  final String prompt;
  final String? negativePrompt;
  final String model;
  final String provider;
  final ImageOperationType operationType;
  final String imagePath;
  final String? outputPath;
  final String status;
  final String? aspectRatio;
  final String? errorMessage;
  final DateTime createdAt;
  final String? signedOutputUrl;
  final String? signedSourceUrl;

  const ImageGenerationRecord({
    required this.id,
    required this.userId,
    required this.prompt,
    this.negativePrompt,
    required this.model,
    required this.provider,
    required this.operationType,
    required this.imagePath,
    this.outputPath,
    required this.status,
    this.aspectRatio,
    this.errorMessage,
    required this.createdAt,
    this.signedOutputUrl,
    this.signedSourceUrl,
  });

  bool get isCompleted => status == 'completed';
  bool get isFailed => status == 'failed';
  bool get hasOutput => (signedOutputUrl ?? '').isNotEmpty;

  ImageGenerationRecord copyWith({
    String? status,
    String? outputPath,
    String? errorMessage,
    String? signedOutputUrl,
    String? signedSourceUrl,
  }) {
    return ImageGenerationRecord(
      id: id,
      userId: userId,
      prompt: prompt,
      negativePrompt: negativePrompt,
      model: model,
      provider: provider,
      operationType: operationType,
      imagePath: imagePath,
      outputPath: outputPath ?? this.outputPath,
      status: status ?? this.status,
      aspectRatio: aspectRatio,
      errorMessage: errorMessage ?? this.errorMessage,
      createdAt: createdAt,
      signedOutputUrl: signedOutputUrl ?? this.signedOutputUrl,
      signedSourceUrl: signedSourceUrl ?? this.signedSourceUrl,
    );
  }

  factory ImageGenerationRecord.fromJson(Map<String, dynamic> json) {
    return ImageGenerationRecord(
      id: (json['id'] ?? '').toString(),
      userId: (json['user_id'] ?? '').toString(),
      prompt: (json['prompt'] ?? '').toString(),
      negativePrompt: json['negative_prompt']?.toString(),
      model: (json['model'] ?? '').toString(),
      provider: (json['provider'] ?? '').toString(),
      operationType:
          ImageOperationType.fromApi(json['operation_type']?.toString()),
      imagePath: (json['image_path'] ?? '').toString(),
      outputPath: json['output_path']?.toString(),
      status: (json['status'] ?? 'completed').toString(),
      aspectRatio: json['aspect_ratio']?.toString(),
      errorMessage: json['error_message']?.toString(),
      createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.now(),
      signedOutputUrl: json['signed_url']?.toString(),
      signedSourceUrl: json['signed_source_url']?.toString(),
    );
  }
}
