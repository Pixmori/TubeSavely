import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

@immutable
class MainState {
  final int currentIndex;
  final int transfersTabIndex;

  const MainState({
    this.currentIndex = 0,
    this.transfersTabIndex = 0,
  });

  MainState copyWith({
    int? currentIndex,
    int? transfersTabIndex,
  }) {
    return MainState(
      currentIndex: currentIndex ?? this.currentIndex,
      transfersTabIndex: transfersTabIndex ?? this.transfersTabIndex,
    );
  }
}

class MainNotifier extends Notifier<MainState> {
  @override
  MainState build() => const MainState();

  void changePage(int index) {
    state = state.copyWith(currentIndex: index);
  }

  void setTransfersTabIndex(int index) {
    state = state.copyWith(transfersTabIndex: index);
  }

  void openTransfers({int tabIndex = 0}) {
    state = state.copyWith(
      transfersTabIndex: tabIndex,
      currentIndex: 1,
    );
  }
}

final mainProvider = NotifierProvider<MainNotifier, MainState>(
  MainNotifier.new,
);
