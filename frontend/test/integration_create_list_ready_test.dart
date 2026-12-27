import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../integration_test/drivers/list_driver.dart';

void main() {
  testWidgets('create-list gesture waits until loading enables the button',
      (tester) async {
    final loaded = ValueNotifier(false);
    addTearDown(loaded.dispose);
    var opened = false;
    await tester.pumpWidget(MaterialApp(
      home: ValueListenableBuilder<bool>(
        valueListenable: loaded,
        builder: (context, ready, _) => Scaffold(
          floatingActionButton: FloatingActionButton(
            key: const ValueKey('create_list_fab'),
            tooltip: 'Neue Liste',
            onPressed: ready ? () => opened = true : null,
            child: const Icon(Icons.add),
          ),
        ),
      ),
    ));
    final timer = Timer(const Duration(milliseconds: 300), () {
      loaded.value = true;
    });
    addTearDown(timer.cancel);

    await ListDriver.instance.tapCreateListFab(tester);

    expect(opened, isTrue);
  });
}
