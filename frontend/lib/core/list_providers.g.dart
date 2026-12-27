// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'list_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(listRepository)
final listRepositoryProvider = ListRepositoryProvider._();

final class ListRepositoryProvider
    extends $FunctionalProvider<ListRepository, ListRepository, ListRepository>
    with $Provider<ListRepository> {
  ListRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'listRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$listRepositoryHash();

  @$internal
  @override
  $ProviderElement<ListRepository> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ListRepository create(Ref ref) {
    return listRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ListRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ListRepository>(value),
    );
  }
}

String _$listRepositoryHash() => r'35f421084942f208e1aa9a8672d651174424e402';

@ProviderFor(myLists)
final myListsProvider = MyListsProvider._();

final class MyListsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ShoppingList>>,
          List<ShoppingList>,
          Stream<List<ShoppingList>>
        >
    with
        $FutureModifier<List<ShoppingList>>,
        $StreamProvider<List<ShoppingList>> {
  MyListsProvider._()
    : super(
        from: null,
        argument: null,
        retry: _manualRetry,
        name: r'myListsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myListsHash();

  @$internal
  @override
  $StreamProviderElement<List<ShoppingList>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<ShoppingList>> create(Ref ref) {
    return myLists(ref);
  }
}

String _$myListsHash() => r'b439eb2d23ddff6592b8c1e8553a618c2e7f3c39';

@ProviderFor(myRecipes)
final myRecipesProvider = MyRecipesProvider._();

final class MyRecipesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ShoppingList>>,
          List<ShoppingList>,
          Stream<List<ShoppingList>>
        >
    with
        $FutureModifier<List<ShoppingList>>,
        $StreamProvider<List<ShoppingList>> {
  MyRecipesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'myRecipesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myRecipesHash();

  @$internal
  @override
  $StreamProviderElement<List<ShoppingList>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<ShoppingList>> create(Ref ref) {
    return myRecipes(ref);
  }
}

String _$myRecipesHash() => r'e15ef7009b0546712831513aa9f72e766024bf63';
