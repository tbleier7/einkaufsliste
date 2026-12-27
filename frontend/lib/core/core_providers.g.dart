// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'core_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(localCache)
final localCacheProvider = LocalCacheProvider._();

final class LocalCacheProvider
    extends
        $FunctionalProvider<
          AsyncValue<LocalCache>,
          LocalCache,
          FutureOr<LocalCache>
        >
    with $FutureModifier<LocalCache>, $FutureProvider<LocalCache> {
  LocalCacheProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'localCacheProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$localCacheHash();

  @$internal
  @override
  $FutureProviderElement<LocalCache> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<LocalCache> create(Ref ref) {
    return localCache(ref);
  }
}

String _$localCacheHash() => r'3e91e53378513d3a52108d935ea16c64cead4a71';
