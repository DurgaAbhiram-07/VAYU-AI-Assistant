import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vayu_flutter/features/image_studio/controllers/image_studio_controller.dart';
import 'package:vayu_flutter/features/image_studio/models/image_generation_record.dart';
import 'package:vayu_flutter/features/image_studio/models/image_model_info.dart';
import 'package:vayu_flutter/features/image_studio/models/image_requests.dart';
import 'package:vayu_flutter/features/image_studio/providers/image_provider_adapter.dart';
import 'package:vayu_flutter/features/image_studio/providers/model_registry.dart';
import 'package:vayu_flutter/features/image_studio/providers/model_router.dart';
import 'package:vayu_flutter/features/image_studio/repositories/image_history_repository.dart';
import 'package:vayu_flutter/features/image_studio/screens/image_studio_screen.dart';
import 'package:vayu_flutter/features/image_studio/services/image_upload_service.dart';

class _TestImageProvider implements ImageProviderInterface {
  bool failNext = false;
  int generateCalls = 0;

  @override
  String get providerId => 'test-provider';

  @override
  Future<ModelCatalogSnapshot> fetchModels() async {
    return ModelCatalogSnapshot(
      models: ModelRegistry.defaultUnconfiguredCatalog
          .map(
            (m) => ImageModelInfo(
              id: m.id,
              provider: m.provider,
              displayName: m.displayName,
              description: m.description,
              operations: m.operations,
              supportsNegativePrompt: m.supportsNegativePrompt,
              supportsMaskInpainting: m.supportsMaskInpainting,
              supportsRemoveBackground: m.supportsRemoveBackground,
              supportsUpscale: m.supportsUpscale,
              supportsQualityOptions: m.supportsQualityOptions,
              maxOutputs: m.maxOutputs,
              supportedAspectRatios: m.supportedAspectRatios,
              tier: m.tier,
              available: m.provider == ImageProviderKind.gemini,
            ),
          )
          .toList(),
      providers: const {'gemini': true, 'stability': false, 'openai': false},
    );
  }

  @override
  Future<ImageOperationResult> generate(ImageGenerateRequest request) async {
    generateCalls++;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    if (failNext) {
      failNext = false;
      throw const ImageStudioApiException(
        code: 'rate_limited',
        message: 'Rate limit exceeded for test model.',
        statusCode: 429,
      );
    }
    return ImageOperationResult(
      outputs: [
        ImageGenerationRecord(
          id: 'gen-$generateCalls',
          userId: 'user-1',
          prompt: request.prompt,
          negativePrompt: request.negativePrompt,
          model: 'gemini-3.1-flash-image',
          provider: 'gemini',
          operationType: ImageOperationType.generate,
          imagePath: '',
          outputPath: 'user-1/outputs/gen-$generateCalls.png',
          status: 'completed',
          aspectRatio: request.aspectRatio,
          createdAt: DateTime(2026, 12, 4),
          signedOutputUrl: '',
        ),
      ],
    );
  }

  @override
  Future<ImageOperationResult> edit(ImageEditRequest request) async {
    throw const ImageStudioApiException(
      code: 'unimplemented',
      message: 'Edit not mocked in this unit test',
    );
  }

  @override
  Future<ImageOperationResult> enhance(ImageEnhanceRequest request) async {
    throw const ImageStudioApiException(
      code: 'unimplemented',
      message: 'Enhance not mocked in this unit test',
    );
  }

  @override
  Future<ImageGenerationRecord> getGenerationStatus(String generationId) async {
    throw const ImageStudioApiException(
      code: 'not_found',
      message: 'Not found',
    );
  }
}

class _EmptyHistoryRepository extends ImageHistoryRepository {
  @override
  Future<ImageHistoryPage> fetchHistory({
    int page = 0,
    ImageOperationType? filter,
  }) async {
    return const ImageHistoryPage(items: [], hasMore: false);
  }

  @override
  Future<void> deleteCreation(ImageGenerationRecord record) async {}
}

void main() {
  test('ModelRouter enforces honest capability and provider availability rules', () {
    final registry = ModelRegistry();
    final router = ModelRouter(registry);

    // Default out-of-the-box catalog already enables AI Horde Free (No Billing)
    final freeDefault = router.resolve(operation: ImageOperationType.generate);
    expect(freeDefault.isSupported, isTrue);
    expect(freeDefault.model?.id, 'aihorde-community');

    // Enable only Gemini models
    registry.updateFromBackend(
      ModelRegistry.defaultUnconfiguredCatalog
          .map(
            (m) => ImageModelInfo(
              id: m.id,
              provider: m.provider,
              displayName: m.displayName,
              description: m.description,
              operations: m.operations,
              supportsNegativePrompt: m.supportsNegativePrompt,
              supportsMaskInpainting: m.supportsMaskInpainting,
              supportsRemoveBackground: m.supportsRemoveBackground,
              supportsUpscale: m.supportsUpscale,
              supportsQualityOptions: m.supportsQualityOptions,
              maxOutputs: m.maxOutputs,
              supportedAspectRatios: m.supportedAspectRatios,
              tier: m.tier,
              available: m.provider == ImageProviderKind.gemini,
            ),
          )
          .toList(),
      const {'gemini': true, 'stability': false, 'openai': false},
    );

    // Generation routes cleanly to Gemini
    final gen = router.resolve(operation: ImageOperationType.generate);
    expect(gen.isSupported, isTrue);
    expect(gen.model?.provider, ImageProviderKind.gemini);

    // Upscale and true alpha background removal honestly report missing Stability/OpenAI secret
    final upscale = router.resolve(
      operation: ImageOperationType.enhance,
      requiresUpscale: true,
    );
    expect(upscale.isSupported, isFalse);

    final bgRemove = router.resolve(
      operation: ImageOperationType.background,
      requiresRemoveBackground: true,
    );
    expect(bgRemove.isSupported, isFalse);

    // Now enable all providers
    registry.updateFromBackend(
      ModelRegistry.defaultUnconfiguredCatalog
          .map(
            (m) => ImageModelInfo(
              id: m.id,
              provider: m.provider,
              displayName: m.displayName,
              description: m.description,
              operations: m.operations,
              supportsNegativePrompt: m.supportsNegativePrompt,
              supportsMaskInpainting: m.supportsMaskInpainting,
              supportsRemoveBackground: m.supportsRemoveBackground,
              supportsUpscale: m.supportsUpscale,
              supportsQualityOptions: m.supportsQualityOptions,
              maxOutputs: m.maxOutputs,
              supportedAspectRatios: m.supportedAspectRatios,
              tier: m.tier,
              available: true,
            ),
          )
          .toList(),
      const {'gemini': true, 'stability': true, 'openai': true},
    );

    expect(
      router.resolve(operation: ImageOperationType.enhance, requiresUpscale: true).model?.id,
      'stability-upscale-conservative',
    );
    expect(
      router.resolve(operation: ImageOperationType.background, requiresRemoveBackground: true).model?.id,
      'stability-edit-suite',
    );
    expect(
      router.resolve(operation: ImageOperationType.generate, requestedOutputs: 4).model?.id,
      'gpt-image-2.5-sunburst',
    );
  });

  test('ImageUploadService validates image file headers and rejects bad types', () {
    final svc = ImageUploadService();
    expect(
      svc.detectImageMimeType(Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0, 0, 0, 0])),
      'image/png',
    );
    expect(
      svc.detectImageMimeType(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0])),
      'image/jpeg',
    );
    expect(
      () => svc.detectImageMimeType(Uint8List.fromList([1, 2, 3, 4]), fileName: 'bad.exe'),
      throwsA(isA<ImageStudioApiException>()),
    );
  });

  test('ImageStudioController handles generation, deduplication, and provider errors', () async {
    final fakeProvider = _TestImageProvider();
    final ctrl = ImageStudioController(
      provider: fakeProvider,
      historyRepository: _EmptyHistoryRepository(),
      allowClientFreeFallback: false,
    );

    await ctrl.initialize();
    expect(ctrl.registry.hasAnyConfiguredModel, isTrue);

    // Launch two overlapping requests; duplicate should be ignored cleanly
    final f1 = ctrl.generateImage(
      const ImageGenerateRequest(prompt: 'Minimal studio portrait'),
    );
    final f2 = ctrl.generateImage(
      const ImageGenerateRequest(prompt: 'Duplicate call'),
    );
    await Future.wait([f1, f2]);
    expect(fakeProvider.generateCalls, 1);
    expect(ctrl.latestOutputs.length, 1);
    expect(ctrl.errorMessage, isNull);

    // Rate limit surfaces error message safely
    fakeProvider.failNext = true;
    await ctrl.generateImage(
      const ImageGenerateRequest(prompt: 'Sunset city'),
    );
    expect(ctrl.errorMessage, contains('Rate limit exceeded'));

    ctrl.dispose();
  });

  testWidgets('ImageStudioScreen renders all 5 sections cleanly on 320x640',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final ctrl = ImageStudioController(
      provider: _TestImageProvider(),
      historyRepository: _EmptyHistoryRepository(),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ImageStudioScreen(isDark: false, controller: ctrl),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('AI Image Studio'), findsOneWidget);
    expect(find.text('Generate Image'), findsOneWidget);

    await tester.ensureVisible(find.text('Edit'));
    await tester.tap(find.text('Edit'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Apply AI Edit'), findsOneWidget);

    await tester.ensureVisible(find.text('Enhance'));
    await tester.tap(find.text('Enhance'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Enhance Photo'), findsOneWidget);

    await tester.ensureVisible(find.text('Background'));
    await tester.tap(find.text('Background'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Apply Background Tool'), findsOneWidget);

    await tester.ensureVisible(find.text('My Creations'));
    await tester.tap(find.text('My Creations'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('No creations saved yet'), findsOneWidget);

    ctrl.dispose();
  });
}
