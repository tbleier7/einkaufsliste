// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'item_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(itemRepository)
final itemRepositoryProvider = ItemRepositoryProvider._();

final class ItemRepositoryProvider
    extends
        $FunctionalProvider<
          AsyncValue<ItemRepository>,
          ItemRepository,
          FutureOr<ItemRepository>
        >
    with $FutureModifier<ItemRepository>, $FutureProvider<ItemRepository> {
  ItemRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'itemRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$itemRepositoryHash();

  @$internal
  @override
  $FutureProviderElement<ItemRepository> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<ItemRepository> create(Ref ref) {
    return itemRepository(ref);
  }
}

String _$itemRepositoryHash() => r'ff957d9f274ec3b900faf9c162b7cbd4e0c2cd10';

@ProviderFor(itemsStream)
final itemsStreamProvider = ItemsStreamFamily._();

final class ItemsStreamProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ShoppingItem>>,
          List<ShoppingItem>,
          Stream<List<ShoppingItem>>
        >
    with
        $FutureModifier<List<ShoppingItem>>,
        $StreamProvider<List<ShoppingItem>> {
  ItemsStreamProvider._({
    required ItemsStreamFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'itemsStreamProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$itemsStreamHash();

  @override
  String toString() {
    return r'itemsStreamProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<List<ShoppingItem>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<ShoppingItem>> create(Ref ref) {
    final argument = this.argument as String;
    return itemsStream(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ItemsStreamProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$itemsStreamHash() => r'bd0dc88dc66da604fb57c3cb6ecda713f36b555e';

final class ItemsStreamFamily extends $Family
    with $FunctionalFamilyOverride<Stream<List<ShoppingItem>>, String> {
  ItemsStreamFamily._()
    : super(
        retry: null,
        name: r'itemsStreamProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  ItemsStreamProvider call(String listId) =>
      ItemsStreamProvider._(argument: listId, from: this);

  @override
  String toString() => r'itemsStreamProvider';
}

/// Derives sorted items from the live stream, unchecked items before checked.

@ProviderFor(sortedItems)
final sortedItemsProvider = SortedItemsFamily._();

/// Derives sorted items from the live stream, unchecked items before checked.

final class SortedItemsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ShoppingItem>>,
          AsyncValue<List<ShoppingItem>>,
          AsyncValue<List<ShoppingItem>>
        >
    with $Provider<AsyncValue<List<ShoppingItem>>> {
  /// Derives sorted items from the live stream, unchecked items before checked.
  SortedItemsProvider._({
    required SortedItemsFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'sortedItemsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$sortedItemsHash();

  @override
  String toString() {
    return r'sortedItemsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<AsyncValue<List<ShoppingItem>>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AsyncValue<List<ShoppingItem>> create(Ref ref) {
    final argument = this.argument as String;
    return sortedItems(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AsyncValue<List<ShoppingItem>> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AsyncValue<List<ShoppingItem>>>(
        value,
      ),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is SortedItemsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$sortedItemsHash() => r'c689d04be1a13c1cd3ff14e25031f4b890f1729a';

/// Derives sorted items from the live stream, unchecked items before checked.

final class SortedItemsFamily extends $Family
    with $FunctionalFamilyOverride<AsyncValue<List<ShoppingItem>>, String> {
  SortedItemsFamily._()
    : super(
        retry: null,
        name: r'sortedItemsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Derives sorted items from the live stream, unchecked items before checked.

  SortedItemsProvider call(String listId) =>
      SortedItemsProvider._(argument: listId, from: this);

  @override
  String toString() => r'sortedItemsProvider';
}
