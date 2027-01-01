// <module>
// Lets household members manage markets and their ordered category definitions.
// </module>

import 'package:einkaufsliste/core/market_catalog/market_catalog.dart';
import 'package:einkaufsliste/presentation/reorderable_drag_handle.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

// <description>
// Shows the shared market list or the editable category order of one market.
// </description>
class MarketCatalogScreen extends ConsumerStatefulWidget {
  const MarketCatalogScreen({super.key, this.marketId});

  final String? marketId;

  @override
  ConsumerState<MarketCatalogScreen> createState() =>
      _MarketCatalogScreenState();
}

// <description>
// Coordinates forms and confirmations and keeps dropped categories in place
// while a newer catalog revision is pending.
// </description>
class _MarketCatalogScreenState extends ConsumerState<MarketCatalogScreen> {
  bool _saving = false;
  Market? _pendingCategoryOrder;

  bool get _editingLocked => _saving || _pendingCategoryOrder != null;

  bool _hasNewerCatalog(List<Market>? markets) {
    final pending = _pendingCategoryOrder;
    return pending != null &&
        markets != null &&
        !markets.any(
          (market) =>
              market.id == pending.id && market.revision <= pending.revision,
        );
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(marketCatalogProvider);
    ref.listen(marketCatalogProvider, (_, next) {
      if (!_saving && _hasNewerCatalog(next.asData?.value)) {
        setState(() => _pendingCategoryOrder = null);
      }
    });
    final market = catalog.value
        ?.where((market) => market.id == widget.marketId)
        .firstOrNull;
    final editingMarket = widget.marketId != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(editingMarket ? market?.name ?? 'Kategorien' : 'Märkte'),
        actions: [
          IconButton(
            tooltip: 'Aktualisieren',
            onPressed: _saving
                ? null
                : () => ref.invalidate(marketCatalogProvider),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: catalog.when(
        data: (markets) {
          if (!editingMarket) return _marketList(markets);
          if (market == null) {
            return const Center(
              child: Text('Dieser Markt ist nicht mehr verfügbar.'),
            );
          }
          return _categoryList(market);
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              error is MarketCatalogUnavailable
                  ? 'Für dieses Konto ist kein Marktkatalog freigegeben.'
                  : 'Die Märkte konnten nicht geladen werden. Bitte aktualisieren.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
      floatingActionButton:
          catalog.hasValue &&
              !catalog.hasError &&
              (!editingMarket || market != null)
          ? FloatingActionButton(
              onPressed: _editingLocked
                  ? null
                  : () =>
                        market == null ? _editMarket() : _editCategory(market),
              tooltip: editingMarket
                  ? 'Kategorie hinzufügen'
                  : 'Markt hinzufügen',
              child: const Icon(Icons.add),
            )
          : null,
    );
  }

  Widget _marketList(List<Market> markets) {
    if (markets.isEmpty) return const Center(child: Text('Noch keine Märkte.'));
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 88),
      itemCount: markets.length,
      itemBuilder: (context, index) {
        final market = markets[index];
        return ListTile(
          key: ValueKey(market.id),
          title: Text(market.name),
          onTap: _editingLocked
              ? null
              : () => context.pushNamed(
                  'marketCategories',
                  pathParameters: {'marketId': market.id},
                ),
          trailing: _editMenu(
            editLabel: 'Umbenennen',
            onEdit: () => _editMarket(market),
            onDelete: () => _deleteMarket(market),
          ),
        );
      },
    );
  }

  Widget _categoryList(Market market) {
    final pending = _pendingCategoryOrder;
    final categories = pending != null && pending.id == market.id
        ? pending.categories
        : market.categories;
    if (categories.isEmpty) {
      return const Center(child: Text('Noch keine Kategorien.'));
    }
    return ReorderableListView.builder(
      padding: const EdgeInsets.only(bottom: 88),
      buildDefaultDragHandles: false,
      itemCount: categories.length,
      onReorderItem: (from, to) {
        if (_editingLocked || from == to) return;
        final reordered = [...categories];
        final moved = reordered.removeAt(from);
        reordered.insert(to, moved);
        _save(
          (repository) => repository.moveCategory(market, from, to),
          pendingCategoryOrder: Market(
            id: market.id,
            name: market.name,
            categories: reordered,
            revision: market.revision,
          ),
        );
      },
      itemBuilder: (context, index) {
        final category = categories[index];
        final details = [
          if (category.description.isNotEmpty) category.description,
          if (category.examples.isNotEmpty) 'Beispiele: ${category.examples}',
        ];
        return ListTile(
          key: ValueKey(category.id),
          leading: ReorderableDragHandle(index: _editingLocked ? null : index),
          title: Text(category.name),
          subtitle: details.isEmpty ? null : Text(details.join('\n')),
          trailing: _editMenu(
            editLabel: 'Bearbeiten',
            onEdit: () => _editCategory(market, category),
            onDelete: () => _deleteCategory(market, category),
          ),
        );
      },
    );
  }

  Widget _editMenu({
    required String editLabel,
    required VoidCallback onEdit,
    required VoidCallback onDelete,
  }) => PopupMenuButton<bool>(
    tooltip: 'Aktionen',
    enabled: !_editingLocked,
    onSelected: (edit) => edit ? onEdit() : onDelete(),
    itemBuilder: (_) => [
      PopupMenuItem(value: true, child: Text(editLabel)),
      const PopupMenuItem(value: false, child: Text('Löschen')),
    ],
  );

  Future<void> _editMarket([Market? market]) async {
    final fields = await showDialog<_EditorValues>(
      context: context,
      builder: (_) => _CatalogEditor(
        title: market == null ? 'Markt hinzufügen' : 'Markt umbenennen',
        name: market?.name ?? '',
      ),
    );
    if (!mounted || fields == null) return;
    await _save(
      (repository) => market == null
          ? repository.createMarket(fields.name)
          : repository.renameMarket(market, fields.name),
    );
  }

  Future<void> _editCategory(Market market, [MarketCategory? category]) async {
    final fields = await showDialog<_EditorValues>(
      context: context,
      builder: (_) => _CatalogEditor(
        title: category == null
            ? 'Kategorie hinzufügen'
            : 'Kategorie bearbeiten',
        name: category?.name ?? '',
        description: category?.description ?? '',
        examples: category?.examples ?? '',
      ),
    );
    if (!mounted || fields == null) return;
    await _save(
      (repository) => repository.saveCategory(
        market,
        categoryId: category?.id,
        name: fields.name,
        description: fields.description,
        examples: fields.examples,
      ),
    );
  }

  Future<void> _deleteMarket(Market market) async {
    if (await _confirmDelete(
          '„${market.name}“ und alle zugehörigen Kategorien löschen?',
        ) &&
        mounted) {
      await _save((repository) => repository.deleteMarket(market));
    }
  }

  Future<void> _deleteCategory(Market market, MarketCategory category) async {
    if (await _confirmDelete('Die Kategorie „${category.name}“ löschen?') &&
        mounted) {
      await _save(
        (repository) => repository.deleteCategory(market, category.id),
      );
    }
  }

  Future<bool> _confirmDelete(String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Löschen'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _save(
    Future<void> Function(MarketCatalogRepository) write, {
    Market? pendingCategoryOrder,
  }) async {
    setState(() {
      _saving = true;
      _pendingCategoryOrder = pendingCategoryOrder;
    });
    String? message;
    try {
      await write(ref.read(marketCatalogRepositoryProvider));
    } on MarketChanged {
      message =
          'Der Markt wurde inzwischen geändert. Bitte versuche es erneut.';
    } catch (_) {
      message = 'Die Änderung konnte nicht gespeichert werden.';
    }
    if (!mounted) return;
    try {
      ref.invalidate(marketCatalogProvider);
      await ref.read(marketCatalogProvider.future);
    } catch (_) {
      // The catalog view displays the refresh error and offers a retry.
    }
    if (!mounted) return;
    final refreshed = ref.read(marketCatalogProvider).asData?.value;
    setState(() {
      _saving = false;
      if (message != null || _hasNewerCatalog(refreshed)) {
        _pendingCategoryOrder = null;
      }
    });
    if (message != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }
}

typedef _EditorValues = ({String name, String description, String examples});

// <description>
// Validates the name and collects optional category details in a shared form.
// </description>
class _CatalogEditor extends StatefulWidget {
  const _CatalogEditor({
    required this.title,
    required this.name,
    this.description,
    this.examples,
  });

  final String title;
  final String name;
  final String? description;
  final String? examples;

  @override
  State<_CatalogEditor> createState() => _CatalogEditorState();
}

// <description>
// Holds form input until it is valid and ready to submit.
// </description>
class _CatalogEditorState extends State<_CatalogEditor> {
  final _form = GlobalKey<FormState>();
  String _name = '';
  String _description = '';
  String _examples = '';

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Name'),
            initialValue: widget.name,
            textCapitalization: TextCapitalization.sentences,
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Bitte einen Namen eingeben.'
                : null,
            onSaved: (value) => _name = value!.trim(),
          ),
          if (widget.description != null)
            TextFormField(
              decoration: const InputDecoration(labelText: 'Beschreibung'),
              initialValue: widget.description,
              textCapitalization: TextCapitalization.sentences,
              minLines: 1,
              maxLines: 4,
              onSaved: (value) => _description = value!.trim(),
            ),
          if (widget.examples != null)
            TextFormField(
              decoration: const InputDecoration(labelText: 'Beispiele'),
              initialValue: widget.examples,
              minLines: 1,
              maxLines: 3,
              onSaved: (value) => _examples = value!.trim(),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Abbrechen'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Speichern')),
    ],
  );

  void _submit() {
    final form = _form.currentState!;
    if (!form.validate()) return;
    form.save();
    Navigator.pop(context, (
      name: _name,
      description: _description,
      examples: _examples,
    ));
  }
}
