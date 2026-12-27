// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'pdf_import_service.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(pdfImportService)
final pdfImportServiceProvider = PdfImportServiceProvider._();

final class PdfImportServiceProvider
    extends
        $FunctionalProvider<
          AsyncValue<PdfImportService>,
          PdfImportService,
          FutureOr<PdfImportService>
        >
    with $FutureModifier<PdfImportService>, $FutureProvider<PdfImportService> {
  PdfImportServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pdfImportServiceProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pdfImportServiceHash();

  @$internal
  @override
  $FutureProviderElement<PdfImportService> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<PdfImportService> create(Ref ref) {
    return pdfImportService(ref);
  }
}

String _$pdfImportServiceHash() => r'0a589aa6df755871b825e4443ba7ba3100958f53';
